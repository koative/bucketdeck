import Foundation

/// What a service charges to keep data for a month, from its public price list. Storage only: requests, traffic,
/// discounts and tax are not in it, so every figure made from it is an estimate.
public struct StoragePricing: Sendable, Equatable {
  /// Prices per GB in the service's own idea of a GB.
  public struct Rate: Sendable, Equatable {
    public let storage: Double
    /// Per GB read back, for classes that charge for it.
    public let retrieval: Double
    /// Per 1,000 objects moved into the class.
    public let transition: Double
  }

  /// "Amazon S3, eu-central-1".
  public let source: String
  public let currencyCode: String
  /// The day the prices were read, "2026-12-14".
  public let checked: String
  /// Anything that makes a bill differ from the per-GB price, such as a monthly minimum.
  public let note: String?
  let bytesPerGB: Double
  let rates: [String: Rate]

  /// The list price for `provider`; nil when there is none, as for self-hosted storage.
  public init?(provider: ProviderPreset, region: String, on date: Date = .now) {
    source = provider == .amazon ? "\(provider.title), \(region)" : provider.title
    let binary = 1_073_741_824.0
    switch provider {
    case .amazon:
      guard let table = AmazonPrices.regions[region] else { return nil }
      rates = table.mapValues {
        Rate(storage: $0.storage, retrieval: $0.retrieval, transition: $0.transition)
      }
      (currencyCode, checked, bytesPerGB) = ("USD", AmazonPrices.published, binary)
      note = "Uses the price of the first 50 TB. Intelligent-Tiering is counted at its most expensive tier."
    case .cloudflareR2:
      // Cloudflare raised Standard from $0.015 to $0.0185; every pay-as-you-go account pays it from this day.
      let raised = date >= Date(timeIntervalSince1970: 1_805_068_800)  // 2027-03-15
      rates = [
        "STANDARD": Rate(storage: raised ? 0.0185 : 0.015, retrieval: 0, transition: 0),
        "STANDARD_IA": Rate(storage: 0.01, retrieval: 0.01, transition: 0),
      ]
      (currencyCode, checked, bytesPerGB) = ("USD", "2026-12-23", 1e9)
      note =
        "The first 10 GB of Standard storage are free."
        + (raised ? "" : " Standard storage goes up to $0.0185 per GB by March 15, 2027.")
    case .backblazeB2:
      rates = ["STANDARD": Rate(storage: 0.00695, retrieval: 0, transition: 0)]
      (currencyCode, checked, bytesPerGB) = ("USD", "2026-12-23", 1e9)
      note = "The first 10 GB are free."
    case .wasabi:
      rates = ["STANDARD": Rate(storage: 0.0078, retrieval: 0, transition: 0)]
      (currencyCode, checked, bytesPerGB) = ("USD", "2026-12-23", binary)
      note = "Wasabi bills at least 1 TB a month and keeps billing deleted files until they are 90 days old."
    case .digitalOceanSpaces:
      rates = ["STANDARD": Rate(storage: 0.02, retrieval: 0, transition: 0)]
      (currencyCode, checked, bytesPerGB) = ("USD", "2026-12-23", binary)
      note = "The $5 monthly subscription includes 250 GB, so small Spaces cost nothing on top of it."
    case .hetzner:
      rates = ["STANDARD": Rate(storage: 0.00626, retrieval: 0, transition: 0)]
      (currencyCode, checked, bytesPerGB) = ("EUR", "2026-12-23", 1e9)
      note = "The monthly base price of €6.49 includes 1 TB. Prices are before VAT."
    case .other:
      return nil
    }
  }

  /// A price the user entered, the same for every storage class.
  public init(pricePerGB: Double, currencyCode: String) {
    source = "Your own price"
    self.currencyCode = currencyCode
    checked = ""
    note = nil
    bytesPerGB = 1e9
    rates = ["STANDARD": Rate(storage: pricePerGB, retrieval: 0, transition: 0)]
  }

  /// What `storageClass` costs; services with a single price charge it for any class.
  public func rate(_ storageClass: String) -> Rate {
    rates[storageClass] ?? rates["STANDARD"] ?? Rate(storage: 0, retrieval: 0, transition: 0)
  }

  /// One object's storage for a month, including the minimum size and archive overhead Amazon bills.
  public func monthlyCost(size: Int64, storageClass: String) -> Double {
    let price = rate(storageClass).storage
    guard rates[storageClass] != nil else { return Double(size) / bytesPerGB * price }
    switch storageClass {
    case "STANDARD_IA", "ONEZONE_IA", "GLACIER_IR":
      return Double(max(size, Self.minimumColdSize)) / bytesPerGB * price
    case "GLACIER", "DEEP_ARCHIVE":
      // 32 KB of index at the archive's price and 8 KB of name and metadata at Standard's.
      return (Double(size + 32_768) * price + 8_192 * rate("STANDARD").storage) / bytesPerGB
    default:
      return Double(size) / bytesPerGB * price
    }
  }

  /// The colder classes bill smaller objects as if they were this big, so moving those rarely pays.
  static let minimumColdSize: Int64 = 131_072
}

/// Standard objects old enough to consider for a colder class, per age limit.
public struct ColdCandidates: Sendable, Equatable {
  public fileprivate(set) var bytes: Int64 = 0
  public fileprivate(set) var objectCount = 0
}

/// What moving a folder's older Standard files to a colder class would change.
public struct ColdStorageOption: Sendable, Equatable, Identifiable {
  public let storageClass: String
  /// Only files last changed at least this long ago are counted.
  public let minimumAgeDays: Int
  public let candidates: ColdCandidates
  public let monthlySaving: Double
  /// Charged once, per object moved.
  public let moveCost: Double
  /// Charged per GB whenever a moved file is read.
  public let retrievalPerGB: Double

  public var id: String { storageClass }
}

/// Adds up a folder's monthly cost and its older files while a scan lists it.
public struct CostTally: Sendable {
  public let pricing: StoragePricing
  public private(set) var total = 0.0
  public private(set) var byClass: [String: Double] = [:]
  private var candidates: [Int: ColdCandidates] = [:]
  private let now: Date

  /// The colder classes worth comparing, each with the age from which its minimum storage period can pay off.
  private static let options = [("STANDARD_IA", 30), ("GLACIER_IR", 90), ("DEEP_ARCHIVE", 365)]

  public init(pricing: StoragePricing, now: Date = .now) {
    self.pricing = pricing
    self.now = now
  }

  /// Returns the object's own cost, which the caller adds to its folder.
  public mutating func add(_ object: ObjectSummary) -> Double {
    let storageClass = object.storageClass ?? "STANDARD"
    let cost = pricing.monthlyCost(size: object.size, storageClass: storageClass)
    total += cost
    byClass[storageClass, default: 0] += cost
    if storageClass == "STANDARD", object.size >= StoragePricing.minimumColdSize,
      let modified = object.lastModified
    {
      let age = now.timeIntervalSince(modified) / 86_400
      for (_, days) in Self.options where age >= Double(days) {
        candidates[days, default: ColdCandidates()].bytes += object.size
        candidates[days, default: ColdCandidates()].objectCount += 1
      }
    }
    return cost
  }

  /// The colder classes this service sells that would lower the bill, biggest saving first.
  public var coldStorageOptions: [ColdStorageOption] {
    Self.options.compactMap { name, days in
      guard pricing.rates[name] != nil, let found = candidates[days] else { return nil }
      let target = pricing.rate(name)
      let overhead = pricing.monthlyCost(size: 0, storageClass: name) * Double(found.objectCount)
      let isArchive = name == "DEEP_ARCHIVE"
      let saving =
        Double(found.bytes) / pricing.bytesPerGB * (pricing.rate("STANDARD").storage - target.storage)
        - (isArchive ? overhead : 0)
      guard saving > 0 else { return nil }
      return ColdStorageOption(
        storageClass: name, minimumAgeDays: days, candidates: found, monthlySaving: saving,
        moveCost: Double(found.objectCount) / 1000 * target.transition, retrievalPerGB: target.retrieval)
    }
    .sorted { $0.monthlySaving > $1.monthlySaving }
  }
}
