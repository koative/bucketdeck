import BucketdeckCore
import Foundation
import Observation

enum FolderSort: String, CaseIterable {
  case name, date, size

  var title: String {
    switch self {
    case .name: "Name"
    case .date: "Date Modified"
    case .size: "Size"
    }
  }
}

/// One folder on screen: its listing, and the same folder at an earlier moment.
@MainActor @Observable
final class FolderModel {
  let target: InsightTarget
  let session: BrowseSession
  private(set) var source: AppModel.DownloadSource?
  private(set) var failure: S3Failure?
  /// Loaded when the user asks to look back in time.
  private(set) var history: FolderHistory?
  /// Nil shows the folder as it is now.
  var moment: Date?

  @ObservationIgnored private let app: AppModel

  init(target: InsightTarget, app: AppModel) {
    self.target = target
    self.app = app
    session = BrowseSession(repository: app.repository)
  }

  var profile: ConnectionProfile? { app.profile(target.profileID) }
  var prefix: String { target.location.prefix }
  var allowsChanges: Bool { profile?.allowsChanges == true && moment == nil }
  var problem: S3Failure? { failure ?? session.failure ?? history?.failure }
  /// Nothing to show yet, and no reason why.
  var isLoadingFirstPage: Bool {
    problem == nil
      && (source == nil || (session.isLoading && session.objects.isEmpty && session.prefixes.isEmpty))
  }

  func load() async {
    await load { [session, target] in
      session.navigate(profile: $0.profile, credentials: $0.credentials, to: target.location)
    }
  }

  /// After a change: the folder again, as far down as it was loaded.
  func reload() async {
    await load { [session] in session.reload(profile: $0.profile, credentials: $0.credentials) }
  }

  private func load(_ begin: (AppModel.DownloadSource) -> Void) async {
    failure = nil
    do {
      let source = try await app.downloadSource(for: target)
      self.source = source
      begin(source)
      while session.isLoading { try await Task.sleep(for: .milliseconds(40)) }
    } catch is CancellationError {
    } catch {
      failure = AppModel.failure(for: error)
    }
  }

  func folder(_ prefix: String) -> InsightTarget? {
    (try? S3Location(bucket: target.location.bucket, prefix: prefix)).map {
      InsightTarget(profileID: target.profileID, location: $0)
    }
  }

  // MARK: Rows

  /// Folders first, then files, sorted within each.
  func rows(sort: FolderSort) -> (folders: [BrowserRow], files: [BrowserRow]) {
    var folders = session.prefixes
    var files = session.objects.map { BrowserRow(object: $0, parentPrefix: prefix) }
    if let moment, let history {
      folders = history.prefixes
      files = VersionTimeline.snapshot(history.versions, at: moment).map {
        BrowserRow(object: $0.summary, parentPrefix: prefix, versionID: $0.versionID)
      }
    }
    // A folder's own marker object says nothing the title doesn't.
    files.removeAll { ObjectChanges.isMarker($0.fullKey) }
    switch sort {
    case .name: files.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    case .date: files.sort { $0.sortModified > $1.sortModified }
    case .size: files.sort { $0.sortSize > $1.sortSize }
    }
    return (
      folders.map { BrowserRow(prefix: $0, parentPrefix: prefix) }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
      files
    )
  }

  // MARK: Time travel

  /// The moments this folder changed, oldest first.
  var moments: [Date] {
    Set((history?.versions ?? []).compactMap(\.lastModified)).sorted()
  }

  func startTimeTravel() {
    guard let source else { return }
    let history = FolderHistory(repository: app.repository, source: source, location: target.location)
    self.history = history
    moment = .now
    history.start()
  }

  func endTimeTravel() {
    history?.cancel()
    history = nil
    moment = nil
  }
}
