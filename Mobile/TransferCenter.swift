import BucketdeckCore
import Foundation
import Observation
import PhotosUI
import SwiftUI

/// Everything that moves or changes files, with its progress. Work goes on while the user browses elsewhere.
@MainActor @Observable
final class TransferCenter {
  struct Job: Identifiable {
    enum State: Equatable {
      case running
      case done
      /// Every file was already there, and the user chose to leave it alone.
      case skipped
      case failed(String)
      case cancelled
    }

    let id = UUID()
    let title: String
    let symbol: String
    let started = Date.now
    /// True when `progress` tells the bytes of one file after another, not of all together.
    var isStepwise = false
    var progress: BatchDownloadProgress?
    var state = State.running
    /// Files changed, once it ended.
    var done = 0
    /// Set for a single uploaded file, so its link is one tap away.
    var shared: (target: InsightTarget, key: String)?

    var fraction: Double? {
      guard isStepwise, let progress, progress.totalFiles > 0 else { return progress?.fraction }
      let current = progress.totalBytes > 0 ? progress.fraction ?? 0 : 0
      return (Double(progress.completedFiles) + current) / Double(progress.totalFiles)
    }
  }

  /// Newest first.
  private(set) var jobs: [Job] = []
  /// Counts finished jobs; screens showing a changed folder reload when it moves.
  private(set) var changes = 0

  @ObservationIgnored private let app: AppModel
  @ObservationIgnored private var tasks: [UUID: Task<Void, Never>] = [:]
  @ObservationIgnored private var background: [UUID: UIBackgroundTaskIdentifier] = [:]
  /// Jobs iOS gave no more time.
  @ObservationIgnored private var expired: Set<UUID> = []
  @ObservationIgnored private var isAsking = false

  init(app: AppModel) { self.app = app }

  var running: [Job] { jobs.filter { $0.state == .running } }

  /// The job worth showing in the small bar: the one running, or one that ended moments ago.
  var featured: Job? { running.first ?? jobs.first { recent.contains($0.id) } }
  private var recent: Set<UUID> = []

  func cancel(_ id: UUID) { tasks[id]?.cancel() }

  func clearFinished() { jobs.removeAll { $0.state != .running } }

  // MARK: Jobs

  /// Copies iOS made for this app, such as files sent from another app's share sheet. Nobody else can see them,
  /// so they must not outlive their upload.
  static func removeCopies(_ files: [URL]) {
    let own = [URL.temporaryDirectory, URL.documentsDirectory.appending(path: "Inbox")]
      .map { $0.resolvingSymlinksInPath().path + "/" }
    for file in files where own.contains(where: file.resolvingSymlinksInPath().path.hasPrefix) {
      try? FileManager.default.removeItem(at: file)
    }
  }

  func upload(_ files: [URL], into target: InsightTarget) {
    let title =
      files.count == 1
      ? "Uploading “\(files[0].lastPathComponent)”" : "Uploading \(countLabel(files.count, "item"))"
    run(title, symbol: "arrow.up", target: target, copies: files) { changes, report in
      // Files picked outside the app's own folder are readable only between these two calls.
      let scoped = files.filter { $0.startAccessingSecurityScopedResource() }
      defer { for file in scoped { file.stopAccessingSecurityScopedResource() } }
      guard
        let plan = try await changes.uploadPlan(files, into: target.location.prefix, ask: self.ask)
      else { return ChangeResult(done: 0, failedKeys: [], cancelled: true) }
      let result = await changes.upload(plan, progress: report)
      if result.done == 1, let key = plan.first?.key, plan.count == 1 { self.finishedUpload = (target, key) }
      return result
    }
  }

  /// Photos leave the library one at a time, each only for as long as its upload takes.
  func upload(_ photos: [PhotosPickerItem], into target: InsightTarget) {
    let title = "Uploading \(countLabel(photos.count, "photo"))"
    run(title, symbol: "arrow.up", target: target, isStepwise: true) { changes, report in
      var (done, failed): (Int, [String]) = (0, [])
      var always: ConflictChoice?
      for (index, photo) in photos.enumerated() {
        @MainActor func step(_ received: Int64, _ total: Int64) {
          report(
            BatchDownloadProgress(
              completedFiles: index, totalFiles: photos.count, receivedBytes: received, totalBytes: total))
        }
        step(0, 0)
        guard let file = try? await photo.loadTransferable(type: PickedFile.self)?.url else {
          if Task.isCancelled { return ChangeResult(done: done, failedKeys: failed, cancelled: true) }
          failed.append("photo \(index + 1)")
          continue
        }
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let plan = try await changes.uploadPlan([file], into: target.location.prefix) { key, _ in
          if let always { return (always, true) }
          let answer = await self.ask(key, photos.count == index + 1 ? 0 : nil)
          if let answer, answer.applyToAll { always = answer.choice }
          return answer
        }
        guard let plan else { return ChangeResult(done: done, failedKeys: failed, cancelled: true) }
        let result = await changes.upload(plan) { step($0.receivedBytes, $0.totalBytes) }
        done += result.done
        failed += result.failedKeys
        if result.cancelled { return ChangeResult(done: done, failedKeys: failed, cancelled: true) }
        if photos.count == 1, done == 1, let key = plan.first?.key { self.finishedUpload = (target, key) }
      }
      return ChangeResult(done: done, failedKeys: failed, cancelled: false)
    }
  }

  func delete(_ rows: [BrowserRow], in target: InsightTarget) {
    let title = rows.count == 1 ? "Deleting “\(rows[0].name)”" : "Deleting \(countLabel(rows.count, "item"))"
    run(title, symbol: "trash", target: target) { changes, report in
      var objects: [ObjectSummary] = []
      for row in rows { objects += try await changes.objects(in: row) }
      return await changes.delete(objects, progress: report)
    }
  }

  func move(_ rows: [BrowserRow], in target: InsightTarget, to prefix: String) {
    let title = rows.count == 1 ? "Moving “\(rows[0].name)”" : "Moving \(countLabel(rows.count, "item"))"
    run(title, symbol: "folder", target: target) { changes, report in
      if let problem = ObjectChanges.moveProblem(rows, to: prefix) {
        throw S3Failure(category: .unknown, message: problem)
      }
      guard let plan = try await changes.movePlan(rows, to: prefix, ask: self.ask) else {
        return ChangeResult(done: 0, failedKeys: [], cancelled: true)
      }
      return await changes.copy(plan, deletingSources: true, progress: report)
    }
  }

  func rename(_ row: BrowserRow, to name: String, in target: InsightTarget) {
    run("Renaming “\(row.name)”", symbol: "pencil", target: target) { changes, report in
      let key = ObjectChanges.parentPrefix(of: row.fullKey) + name + (row.isFolder ? "/" : "")
      guard let plan = try await changes.renamePlan(row, to: key) else {
        throw S3Failure(category: .unknown, message: "“\(name)” already exists here.")
      }
      return await changes.copy(plan, deletingSources: true, progress: report)
    }
  }

  func createFolder(_ name: String, in target: InsightTarget) {
    run("Creating “\(name)”", symbol: "folder.badge.plus", target: target) { changes, report in
      let key = target.location.prefix + name + "/"
      guard try await !changes.exists(prefix: key) else {
        throw S3Failure(category: .unknown, message: "“\(name)” already exists here.")
      }
      return await changes.upload([UploadItem(source: nil, key: key, size: 0)], progress: report)
    }
  }

  /// Puts an earlier version back as the current one. The versions in between stay.
  func restore(_ version: ObjectVersion, in target: InsightTarget) {
    run(
      "Restoring “\(ObjectChanges.name(of: version.key))”", symbol: "clock.arrow.circlepath", target: target
    ) {
      changes, report in
      await changes.copy(
        [
          CopyItem(
            sourceKey: version.key, sourceVersionID: version.versionID, size: version.size,
            destinationKey: version.key)
        ], deletingSources: false, progress: report)
    }
  }

  // MARK: Running

  @ObservationIgnored private var finishedUpload: (target: InsightTarget, key: String)?

  private func run(
    _ title: String, symbol: String, target: InsightTarget, copies: [URL] = [], isStepwise: Bool = false,
    _ body:
      @escaping @MainActor (ObjectChanges, @escaping @MainActor (BatchDownloadProgress) -> Void) async throws
      ->
      ChangeResult
  ) {
    let job = Job(title: title, symbol: symbol, isStepwise: isStepwise)
    jobs.insert(job, at: 0)
    // A phone that locks itself would end a long upload half a minute later.
    UIApplication.shared.isIdleTimerDisabled = true
    // Gives work that is already running a little longer when the user leaves the app.
    // shortcut: iOS grants about 30 seconds; use BGContinuedProcessingTask once it can be tried on a device.
    background[job.id] = UIApplication.shared.beginBackgroundTask(withName: title) { [weak self] in
      self?.expired.insert(job.id)
      self?.cancel(job.id)
      // iOS ends apps that hold on to their time; stopping cleanly gets two seconds of it.
      Task {
        try? await Task.sleep(for: .seconds(2))
        self?.endBackground(job.id)
      }
    }
    tasks[job.id] = Task {
      var state = Job.State.done
      var done = 0
      do {
        // Read again now: Allow Changes may have been turned off since the screen was opened.
        let source = try await app.downloadSource(for: target)
        guard source.profile.allowsChanges else {
          throw S3Failure(
            category: .unsupportedOperation,
            message: "“\(source.profile.name)” is read-only. Turn on Allow Changes in its settings.")
        }
        let result = try await body(ObjectChanges(repository: app.repository, source: source)) { progress in
          self.update(job.id) { $0.progress = progress }
        }
        done = result.done
        if result.cancelled {
          state = .cancelled
        } else if result.done == 0, result.failedKeys.isEmpty {
          state = .skipped
        } else if !result.failedKeys.isEmpty {
          state = .failed("\(countLabel(result.failedKeys.count, "item")) couldn’t be changed.")
        }
      } catch {
        state = Task.isCancelled ? .cancelled : .failed(AppModel.failure(for: error).message)
      }
      if expired.remove(job.id) != nil, state == .cancelled {
        state = .failed("iOS stopped this after you left the app. Keep Bucketdeck open until it’s done.")
      }
      Self.removeCopies(copies)
      let shared = finishedUpload
      finishedUpload = nil
      update(job.id) {
        $0.state = state
        $0.done = done
        $0.shared = shared
      }
      tasks[job.id] = nil
      changes += 1
      if case .failed = state { recent.insert(job.id) } else { feature(job.id) }
      UIApplication.shared.isIdleTimerDisabled = !running.isEmpty
      endBackground(job.id)
    }
  }

  private func endBackground(_ id: UUID) {
    if let task = background.removeValue(forKey: id) { UIApplication.shared.endBackgroundTask(task) }
  }

  /// Keeps a finished job in the small bar long enough to be read.
  private func feature(_ id: UUID) {
    recent.insert(id)
    Task {
      try? await Task.sleep(for: .seconds(6))
      recent.remove(id)
    }
  }

  func dismiss(_ id: UUID) { recent.remove(id) }

  private func update(_ id: UUID, _ change: (inout Job) -> Void) {
    guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
    change(&jobs[index])
  }

  private func ask(_ key: String, _ more: Int?) async -> ConflictAnswer? {
    // One question at a time; a second job waits for the first one's answer.
    while isAsking {
      try? await Task.sleep(for: .milliseconds(200))
      if Task.isCancelled { return nil }
    }
    isAsking = true
    defer { isAsking = false }
    return await ConflictAlert.ask(ObjectChanges.name(of: key), more: more)
  }
}
