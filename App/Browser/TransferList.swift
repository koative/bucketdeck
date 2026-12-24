import BucketdeckCore
import Foundation
import Observation

/// `move` = rename or move (copy, then delete the source); `copy` = ⌥-drop copies; `restore` = copy an old
/// version onto its key.
enum TransferKind {
  case download, upload, move, copy, restore, delete
}

struct TransferResult {
  let message: String
  let succeeded: Bool
  /// Shown in Finder on request: the downloaded file or folder.
  let reveal: URL?
  let failedKeys: [String]
}

extension TransferResult {
  init(_ result: BatchDownloadResult) {
    let downloaded = countLabel(result.downloaded, "file")
    let message =
      result.cancelled
      ? "Stopped after \(downloaded)"
      : result.failedKeys.isEmpty
        ? "Downloaded \(downloaded)"
        : "Downloaded \(downloaded) · \(result.failedKeys.count.formatted()) failed"
    self.init(
      message: message, succeeded: !result.cancelled && result.failedKeys.isEmpty,
      reveal: result.directory, failedKeys: result.failedKeys)
  }

  /// `verb` in the past: "Moved 3 files".
  init(_ result: ChangeResult, _ verb: String) {
    let done = countLabel(result.done, "file")
    let message =
      result.cancelled
      ? "Stopped after \(done)"
      : result.failedKeys.isEmpty
        ? "\(verb) \(done)"
        : "\(verb) \(done) · \(result.failedKeys.count.formatted()) failed"
    self.init(
      message: message, succeeded: !result.cancelled && result.failedKeys.isEmpty, reveal: nil,
      failedKeys: result.failedKeys)
  }
}

extension BatchDownloadProgress {
  /// Shown while a transfer lists what it will do.
  static let preparing = BatchDownloadProgress(
    completedFiles: 0, totalFiles: 0, receivedBytes: 0, totalBytes: 0)
}

/// One download or write in the transfers bar; several run at once. `result` is set once it has finished.
@MainActor @Observable
final class Transfer: Identifiable {
  let id = UUID()
  let kind: TransferKind
  /// Nil for several files.
  let name: String?
  var progress: BatchDownloadProgress { didSet { onChange?() } }
  fileprivate(set) var result: TransferResult? { didSet { onChange?() } }
  @ObservationIgnored fileprivate var onChange: (@MainActor () -> Void)?
  @ObservationIgnored fileprivate var task: Task<Void, Never>?

  fileprivate init(kind: TransferKind, name: String?, progress: BatchDownloadProgress) {
    self.kind = kind
    self.name = name
    self.progress = progress
  }

  var isRunning: Bool { result == nil }
}

/// Finder-style prompt shown while an upload or move waits for an answer.
struct ConflictPrompt: Identifiable {
  let id: UUID
  /// The waiting transfer; cancelling it withdraws the prompt.
  let transferID: Transfer.ID
  /// The file name, as the user knows it.
  let name: String
  /// The destination key that already exists.
  let key: String
  /// Always false: folders merge, files conflict.
  let isFolder: Bool
  /// Conflicts after this one in the same operation, for "Apply to all".
  let remaining: Int
}

/// The transfers of a browser window, and the questions they wait on.
@MainActor @Observable
final class TransferList {
  /// Running and finished transfers, oldest first.
  private(set) var all: [Transfer] = []
  /// Prompts of transfers waiting in `askConflict`, oldest first; one dialog at a time shows the first.
  private var pendingConflicts:
    [(prompt: ConflictPrompt, answer: CheckedContinuation<ConflictAnswer?, Never>)] =
      []
  var conflicts: [ConflictPrompt] { pendingConflicts.map(\.prompt) }
  /// Shown as a dialog until answered or its transfer is cancelled.
  var conflict: ConflictPrompt? { pendingConflicts.first?.prompt }
  var isWorking: Bool { all.contains(where: \.isRunning) }

  /// Notifications and Dock progress; nil in tests.
  @ObservationIgnored var attention: Attention?

  /// Adds a running transfer and runs `work` for it. A cancelled transfer that throws leaves the bar.
  func start(
    _ kind: TransferKind, name: String?, _ progress: BatchDownloadProgress,
    _ work: @escaping @MainActor (Transfer) async throws -> TransferResult
  ) {
    let transfer = Transfer(kind: kind, name: name, progress: progress)
    transfer.onChange = { [weak self] in self?.updateDock() }
    all.append(transfer)
    attention?.prepare()
    transfer.task = Task {
      do {
        transfer.result = try await work(transfer)
      } catch {
        let verb =
          switch kind {
          case .download: "download"
          case .upload: "upload"
          case .move: "move"
          case .copy: "copy"
          case .restore: "restore"
          case .delete: "delete"
          }
        if Task.isCancelled {
          all.removeAll { $0 === transfer }
        } else {
          transfer.result = TransferResult(
            message: "Couldn’t \(verb) \(name ?? "the files"). \(AppModel.failure(for: error).message)",
            succeeded: false, reveal: nil, failedKeys: [])
        }
      }
      transfer.task = nil
      if let result = transfer.result {
        attention?.notify(result.succeeded ? "Transfer finished" : "Transfer needs attention", result.message)
      }
      updateDock()
    }
  }

  /// Stops the transfer; its waiting conflict prompts are withdrawn so it can stop.
  func cancel(_ id: Transfer.ID) {
    all.first { $0.id == id }?.task?.cancel()
    let withdrawn = pendingConflicts.filter { $0.prompt.transferID == id }
    pendingConflicts.removeAll { $0.prompt.transferID == id }
    for conflict in withdrawn { conflict.answer.resume(returning: nil) }
  }

  /// Removes a finished transfer from the bar.
  func dismiss(_ id: Transfer.ID) {
    all.removeAll { $0.id == id && !$0.isRunning }
  }

  func clearFinished() {
    all.removeAll { !$0.isRunning }
  }

  /// Shows `message` as a failed transfer, for actions that never started one.
  func showFailure(_ kind: TransferKind, _ message: String) {
    let transfer = Transfer(kind: kind, name: nil, progress: .preparing)
    transfer.result = TransferResult(message: message, succeeded: false, reveal: nil, failedKeys: [])
    all.append(transfer)
  }

  private func updateDock() {
    let running = all.filter(\.isRunning)
    let fractions = running.compactMap(\.progress.fraction)
    attention?.showProgress(fractions.isEmpty ? nil : fractions.reduce(0, +) / Double(fractions.count))
  }

  // MARK: Conflicts

  /// Queues a prompt for `transfer` and waits for `resolveConflict`; nil when the transfer is cancelled instead.
  func askConflict(for transfer: Transfer, key: String, remaining: Int) async -> ConflictAnswer? {
    guard !Task.isCancelled else { return nil }
    return await withCheckedContinuation { continuation in
      let prompt = ConflictPrompt(
        id: UUID(), transferID: transfer.id, name: ObjectChanges.name(of: key), key: key, isFolder: false,
        remaining: remaining)
      pendingConflicts.append((prompt, continuation))
    }
  }

  /// Answers the prompt on screen (the oldest); the next one, if any, shows after it.
  func resolveConflict(_ choice: ConflictChoice, applyToAll: Bool) {
    guard !pendingConflicts.isEmpty else { return }
    pendingConflicts.removeFirst().answer.resume(returning: (choice, applyToAll))
  }
}
