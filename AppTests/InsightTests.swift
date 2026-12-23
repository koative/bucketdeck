import BucketdeckCore
import CoreGraphics
import Foundation
import Testing

@testable import Bucketdeck

struct TreemapTests {
  static let cases: [[Double]] = [
    [6, 6, 4, 3, 2, 2, 1],
    [1, 1000, 3, 7, 500, 2, 2, 90],
    (1...200).map { Double($0 * $0) },
    [5, 5],
  ]
  let bounds = CGRect(x: 10, y: 20, width: 600, height: 400)

  @Test(arguments: cases)
  func preservesAreaAndStaysInBounds(_ values: [Double]) {
    let rects = Treemap.layout(values, in: bounds)
    #expect(rects.count == values.count)
    let total = values.reduce(0, +)
    let area = rects.reduce(0) { $0 + $1.width * $1.height }
    #expect(abs(area - bounds.width * bounds.height) / (bounds.width * bounds.height) < 0.005)
    for (value, rect) in zip(values, rects) {
      #expect(bounds.insetBy(dx: -1e-6, dy: -1e-6).contains(rect))
      // Order preserved: each rect's share of the area matches its own value.
      let share = rect.width * rect.height / (bounds.width * bounds.height)
      #expect(abs(share - value / total) < 1e-6)
    }
  }

  @Test func nonPositiveValuesGetEmptyRects() {
    let rects = Treemap.layout([0, 4, -3, .nan, 4], in: bounds)
    #expect(rects[0].isEmpty && rects[2].isEmpty && rects[3].isEmpty)
    #expect(abs(rects[1].width * rects[1].height - 120_000) < 1e-6)
    #expect(abs(rects[4].width * rects[4].height - 120_000) < 1e-6)
  }

  @Test func singleValueFillsRect() {
    #expect(Treemap.layout([42], in: bounds) == [bounds])
  }

  @Test func emptyInputOrRect() {
    #expect(Treemap.layout([], in: bounds).isEmpty)
    #expect(Treemap.layout([1, 2], in: .zero) == [.zero, .zero])
  }
}

@MainActor @Test func bucketFactsKeepSizesPerKindAndPerConnection() throws {
  var summary = StorageSummary(prefix: "")
  summary.add(
    [("films/a.mov", 7), ("films/b.zip", 2), ("cover.jpg", 4), ("empty.mp3", 0)].map {
      ObjectSummary(key: $0.0, size: Int64($0.1), lastModified: nil, eTag: nil)
    })
  let facts = BucketFacts(summary, measured: Date(timeIntervalSince1970: 0))
  #expect(facts.bytes == 13)
  #expect(facts.objects == 4)
  #expect(facts.parts.map(\.kind) == [.video, .image, .archive])
  #expect(facts.parts.map(\.bytes) == [7, 4, 2])

  let suite = "BucketFactsTests"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let profile = UUID()
  facts.save(bucket: "films", profileID: profile, in: defaults)
  facts.save(bucket: "photos", profileID: profile, in: defaults)
  let saved = BucketFacts.load(defaults.data(forKey: BucketFacts.key(profile)))
  #expect(saved == ["films": facts, "photos": facts])
  #expect(defaults.data(forKey: BucketFacts.key(UUID())) == nil)
}
