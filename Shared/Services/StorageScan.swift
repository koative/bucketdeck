import BucketdeckCore
import Foundation
import Observation

/// Sums sizes under a folder (per child folder and storage class) by listing every object below it.
@MainActor @Observable
final class StorageScan {
  let location: S3Location
  private(set) var summary: StorageSummary
  private(set) var scannedObjects = 0
  /// True when the scan stopped at `limit` objects with more left to list.
  private(set) var truncated = false
  /// True once `cancel` ended the scan early.
  private(set) var stopped = false
  private(set) var isRunning = false
  private(set) var failure: S3Failure?

  /// The totals leave something out.
  var isPartial: Bool { truncated || stopped }

  /// Counts every page. `summary` follows in steps of a tenth, since showing it sorts all its folders.
  @ObservationIgnored private var total: StorageSummary
  @ObservationIgnored private let repository: any S3Repository
  @ObservationIgnored private let source: AppModel.DownloadSource
  @ObservationIgnored private let limit: Int
  @ObservationIgnored private let pricing: StoragePricing?
  /// Internal so tests can await a scan deterministically.
  @ObservationIgnored private(set) var task: Task<Void, Never>?

  init(
    repository: any S3Repository,
    source: AppModel.DownloadSource,
    location: S3Location,
    pricing: StoragePricing? = nil,
    limit: Int = 2_000_000
  ) {
    self.pricing = pricing
    self.repository = repository
    self.source = source
    self.location = location
    self.limit = limit
    total = StorageSummary(prefix: location.prefix, pricing: pricing)
    summary = total
  }

  /// Restarts the scan from scratch.
  func start() {
    cancel()
    total = StorageSummary(prefix: location.prefix, pricing: pricing)
    summary = total
    scannedObjects = 0
    truncated = false
    stopped = false
    failure = nil
    isRunning = true
    // Holds the scan only while adding a page, so listing ends when the screen showing it is gone.
    task = Task { [weak self, repository, source, location] in
      do {
        try await source.forEachObjectPage(repository, prefix: location.prefix) { [weak self] page in
          self?.add(page) ?? false
        }
      } catch {
        guard !Task.isCancelled else { return }
        self?.failure = AppModel.failure(for: error)
      }
      self?.finish()
    }
  }

  /// False once there is no more room.
  private func add(_ page: ObjectPage) -> Bool {
    let room = limit - scannedObjects
    let objects = page.objects.prefix(room)
    total.add(Array(objects))
    scannedObjects += objects.count
    truncated = page.objects.count > room || (page.objects.count == room && page.nextToken != nil)
    if scannedObjects > summary.objectCount * 11 / 10 { summary = total }
    return !truncated
  }

  private func finish() {
    summary = total
    isRunning = false
  }

  /// Stops listing and keeps the totals scanned so far.
  func cancel() {
    task?.cancel()
    task = nil
    guard isRunning else { return }
    stopped = true
    finish()
  }
}
