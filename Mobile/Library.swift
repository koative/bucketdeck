import BucketdeckCore
import Foundation
import Observation

/// Every connection with its buckets, plus what was last measured about each bucket.
@MainActor @Observable
final class Library {
  enum Buckets: Equatable {
    case loading
    case loaded([String])
    case failed(S3Failure)
  }

  let app: AppModel
  private(set) var buckets: [UUID: Buckets] = [:]
  private(set) var facts: [String: BucketMeasure]
  private(set) var isReady = false
  /// A folder that Spotlight or a shortcut asked for; the root view opens it.
  var requested: InsightTarget?

  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private var starting: Task<Void, Never>?

  init(app: AppModel, defaults: UserDefaults = .standard) {
    self.app = app
    self.defaults = defaults
    facts =
      defaults.data(forKey: "bucketFacts")
      .flatMap { try? JSONDecoder().decode([String: BucketMeasure].self, from: $0) } ?? [:]
  }

  /// Loads everything once; later callers wait for the same start.
  func start() async {
    let start =
      starting
      ?? Task {
        await app.loadProfilesIfNeeded()
        isReady = true
        await refresh()
      }
    starting = start
    await start.value
  }

  func refresh() async {
    await withTaskGroup { group in
      for profile in app.profiles { group.addTask { await self.refresh(profile) } }
    }
  }

  /// Lists a connection's buckets; what was shown before stays until the answer is in.
  func refresh(_ profile: ConnectionProfile) async {
    if case .loaded = buckets[profile.id] {} else { buckets[profile.id] = .loading }
    do {
      if let known = profile.knownBucket, !known.isEmpty {
        buckets[profile.id] = .loaded([known])
      } else {
        let found = try await app.repository.listBuckets(
          profile: profile, credentials: try await app.credentials(for: profile))
        buckets[profile.id] = .loaded(found.sorted())
      }
    } catch is CancellationError {
    } catch {
      buckets[profile.id] = .failed(AppModel.failure(for: error))
    }
    // The samples live in memory, so measuring them costs nobody a request.
    if profile.isDemo { await measureSamples(profile) }
  }

  func names(_ profile: ConnectionProfile) -> [String] {
    if case .loaded(let names) = buckets[profile.id] { names } else { [] }
  }

  /// Where a bucket opens: its root, or the connection's starting folder.
  func home(_ bucket: String, in profile: ConnectionProfile) -> InsightTarget? {
    let prefix = profile.knownBucket == bucket ? profile.startingPrefix : ""
    return (try? S3Location(bucket: bucket, prefix: prefix)).map {
      InsightTarget(profileID: profile.id, location: $0)
    }
  }

  /// A connection's buckets, then its pinned folders.
  func places(_ profile: ConnectionProfile) -> [InsightTarget] {
    let homes = names(profile).compactMap { home($0, in: profile) }
    let pinned = profile.favorites.map { InsightTarget(profileID: profile.id, location: $0) }
    return homes + pinned.filter { !homes.contains($0) }
  }

  func facts(_ bucket: String, in profileID: UUID) -> BucketMeasure? { facts["\(profileID)/\(bucket)"] }

  func record(_ scan: StorageScan, in profileID: UUID) {
    guard scan.location.prefix.isEmpty, !scan.isRunning, !scan.isPartial, scan.failure == nil else { return }
    facts["\(profileID)/\(scan.location.bucket)"] = BucketMeasure(scan.summary)
    defaults.set(try? JSONEncoder().encode(facts), forKey: "bucketFacts")
  }

  func remove(_ profile: ConnectionProfile) async throws {
    try await app.delete(profile)
    buckets[profile.id] = nil
    facts = facts.filter { !$0.key.hasPrefix("\(profile.id)/") }
    defaults.set(try? JSONEncoder().encode(facts), forKey: "bucketFacts")
  }

  private func measureSamples(_ profile: ConnectionProfile) async {
    for bucket in names(profile) where facts(bucket, in: profile.id) == nil {
      guard let target = home(bucket, in: profile), let source = try? await app.downloadSource(for: target)
      else { continue }
      let scan = StorageScan(
        repository: app.repository, source: source, location: target.location, pricing: profile.pricing)
      scan.start()
      await scan.task?.value
      record(scan, in: profile.id)
    }
  }
}

/// What a finished scan learned about a whole bucket, kept so its card can show it next time.
struct BucketMeasure: Codable, Equatable {
  struct Share: Codable, Equatable {
    let kind: String
    let bytes: Int64
  }

  let bytes: Int64
  let objectCount: Int
  let monthlyCost: Double?
  let currencyCode: String?
  /// Largest first.
  let kinds: [Share]
  /// Bytes of each top-level folder.
  let folders: [String: Int64]?
  let measured: Date

  @MainActor init(_ summary: StorageSummary) {
    bytes = summary.totalBytes
    objectCount = summary.objectCount
    monthlyCost = summary.cost?.total
    currencyCode = summary.cost?.pricing.currencyCode
    kinds = summary.kinds.map { Share(kind: $0.kind.title, bytes: $0.bytes) }
    folders = Dictionary(
      summary.children.filter(\.isFolder).map { ($0.name, $0.bytes) }, uniquingKeysWith: { first, _ in first }
    )
    measured = .now
  }

  /// "616.7 GB · 356 items".
  var line: String {
    "\(bytes.formatted(.byteCount(style: .file))) · \(countLabel(objectCount, "item"))"
  }

  var price: String? {
    guard let monthlyCost, let currencyCode else { return nil }
    return money(monthlyCost, currencyCode)
  }
}

extension StorageSummary {
  /// Bytes per kind of file, in subfolders too, largest first.
  @MainActor var kinds: [(kind: FileKind, bytes: Int64)] {
    var totals: [FileKind: Int64] = [:]
    for node in children {
      guard node.isFolder else {
        totals[FileKind(node), default: 0] += node.bytes
        continue
      }
      for (type, bytes) in contents[node.id] ?? [:] {
        totals[FileKind(fileExtension: type), default: 0] += bytes
      }
    }
    return totals.filter { $0.value > 0 }.map { (kind: $0.key, bytes: $0.value) }
      .sorted { $0.bytes > $1.bytes }
  }
}

extension FileKind {
  init?(title: String) {
    guard let kind = Self.allCases.first(where: { $0.title == title }) else { return nil }
    self = kind
  }
}

extension AppModel {
  func profile(_ id: UUID) -> ConnectionProfile? { profiles.first { $0.id == id } }
}
