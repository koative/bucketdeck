import Foundation
import Testing

@testable import BucketdeckCore

private let gigabyte: Int64 = 1_073_741_824
private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func object(_ key: String, _ size: Int64, days: Double, _ storageClass: String? = nil)
  -> ObjectSummary
{
  ObjectSummary(
    key: key, size: size, lastModified: now.addingTimeInterval(-days * 86_400), eTag: nil,
    storageClass: storageClass)
}

private func near(_ value: Double?, _ expected: Double) -> Bool {
  abs((value ?? .infinity) - expected) < 0.000_001
}

@Test func amazonPricesFollowRegionAndClassMinimums() throws {
  let pricing = try #require(StoragePricing(provider: .amazon, region: "us-east-1"))
  #expect(near(pricing.monthlyCost(size: 100 * gigabyte, storageClass: "STANDARD"), 2.3))
  // A 1 KB file in Standard-IA is billed as 128 KB.
  #expect(
    near(
      pricing.monthlyCost(size: 1024, storageClass: "STANDARD_IA"),
      Double(131_072) / Double(gigabyte) * 0.0125))
  // Deep Archive adds 32 KB at its own price and 8 KB at Standard's.
  #expect(
    near(
      pricing.monthlyCost(size: gigabyte, storageClass: "DEEP_ARCHIVE"),
      0.00099 + (32_768 * 0.00099 + 8_192 * 0.023) / Double(gigabyte)))
  #expect(StoragePricing(provider: .amazon, region: "cn-north-1") == nil)
  #expect(StoragePricing(provider: .other, region: "garage") == nil)
}

@Test func everyListedRegionPricesTheCommonClasses() {
  for (region, table) in AmazonPrices.regions {
    let standard = table["STANDARD"]?.storage ?? 0
    #expect(standard > 0.01 && standard < 0.1, "\(region)")
    #expect((table["DEEP_ARCHIVE"]?.storage ?? 1) < standard / 5, "\(region)")
  }
}

@Test func r2PriceRisesOnItsAnnouncedDate() throws {
  let before = try #require(StoragePricing(provider: .cloudflareR2, region: "auto", on: now))
  let after = try #require(
    StoragePricing(provider: .cloudflareR2, region: "auto", on: Date(timeIntervalSince1970: 1_805_068_800)))
  #expect(near(before.monthlyCost(size: 1_000_000_000, storageClass: "STANDARD"), 0.015))
  #expect(near(after.monthlyCost(size: 1_000_000_000, storageClass: "STANDARD"), 0.0185))
}

@Test func singlePriceServicesChargeItForAnyClass() {
  let pricing = StoragePricing(pricePerGB: 0.01, currencyCode: "EUR")
  #expect(near(pricing.monthlyCost(size: 1_000_000_000, storageClass: "GLACIER"), 0.01))
}

@Test func summaryAddsCostsPerFolderAndClass() throws {
  let pricing = try #require(StoragePricing(provider: .amazon, region: "us-east-1"))
  var summary = StorageSummary(prefix: "", pricing: pricing)
  summary.add([
    object("video/a.mov", 10 * gigabyte, days: 1), object("video/b.mov", 10 * gigabyte, days: 1),
    object("cold/c.tar", 100 * gigabyte, days: 1, "GLACIER_IR"),
  ])
  #expect(near(summary.children.first { $0.name == "video" }?.monthlyCost, 0.46))
  #expect(near(summary.children.first { $0.name == "cold" }?.monthlyCost, 0.4))
  #expect(near(summary.cost?.total, 0.86))
  #expect(near(summary.cost?.byClass["GLACIER_IR"], 0.4))
}

@Test func coldStorageCountsOnlyOldStandardFilesWorthMoving() throws {
  var tally = CostTally(
    pricing: try #require(StoragePricing(provider: .amazon, region: "us-east-1")), now: now)
  _ = tally.add(object("fresh", 100 * gigabyte, days: 5))
  _ = tally.add(object("old", 100 * gigabyte, days: 40))
  _ = tally.add(object("tiny", 1024, days: 400))
  _ = tally.add(object("already", 100 * gigabyte, days: 400, "STANDARD_IA"))

  let options = tally.coldStorageOptions
  #expect(options.map(\.storageClass) == ["STANDARD_IA"])
  #expect(options.first?.candidates.objectCount == 1)
  #expect(near(options.first?.monthlySaving, 100 * (0.023 - 0.0125)))
  #expect(near(options.first?.moveCost, 0.00001))
}

@Test func coldStorageIsOnlyOfferedWhereItIsSold() throws {
  var tally = CostTally(
    pricing: try #require(StoragePricing(provider: .wasabi, region: "eu-central-1")), now: now)
  _ = tally.add(object("old", 100 * gigabyte, days: 400))
  #expect(tally.coldStorageOptions.isEmpty)
}
