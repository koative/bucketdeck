import BucketdeckCore
import Foundation

/// The per-GB price a user entered for a connection: their own servers, or a rate they negotiated.
struct CustomPrice: Codable, Equatable {
  var perGB: Double
  var currencyCode: String

  private static func key(_ id: UUID) -> String { "storagePrice.\(id.uuidString)" }

  static func load(for id: UUID, from defaults: UserDefaults = .standard) -> CustomPrice? {
    defaults.data(forKey: key(id)).flatMap { try? JSONDecoder().decode(CustomPrice.self, from: $0) }
  }

  static func save(_ price: CustomPrice?, for id: UUID, to defaults: UserDefaults = .standard) {
    defaults.set(price.flatMap { try? JSONEncoder().encode($0) }, forKey: key(id))
  }
}

extension ConnectionProfile {
  /// The user's own price, else the service's list price; nil when neither is known.
  var pricing: StoragePricing? {
    if let custom = CustomPrice.load(for: id) {
      return StoragePricing(pricePerGB: custom.perGB, currencyCode: custom.currencyCode)
    }
    return StoragePricing(provider: provider, region: region)
  }
}

/// "$12.40"; amounts that would round to nothing read "less than $0.01".
func money(_ amount: Double, _ currencyCode: String) -> String {
  let format = FloatingPointFormatStyle<Double>.Currency(code: currencyCode)
  if amount > 0, amount < 0.01 { return "less than \(0.01.formatted(format))" }
  return amount.formatted(amount >= 1000 ? format.precision(.fractionLength(0)) : format)
}
