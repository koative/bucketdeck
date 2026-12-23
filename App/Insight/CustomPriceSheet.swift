import BucketdeckCore
import SwiftUI

/// Asks for a price per GB where there is no price list, or to replace it.
struct CustomPriceSheet: View {
  let profile: ConnectionProfile
  let saved: () -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var price: Double?
  @State private var currency: String

  init(profile: ConnectionProfile, saved: @escaping () -> Void) {
    self.profile = profile
    self.saved = saved
    let custom = CustomPrice.load(for: profile.id)
    _price = State(initialValue: custom?.perGB)
    _currency = State(initialValue: custom?.currencyCode ?? Locale.current.currency?.identifier ?? "USD")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Your Storage Price").font(.title2.weight(.semibold)).padding([.horizontal, .top], 20)
      Form {
        TextField(value: $price, format: .number.precision(.fractionLength(0...6)), prompt: Text("0.005")) {
          Text("Price per GB a month")
          Text("What you pay “\(profile.name)”, or what a GB on your own disks costs you.")
        }
        TextField("Currency", text: $currency, prompt: Text("USD"))
      }
      .formStyle(.grouped)
      .fixedSize(horizontal: false, vertical: true)
      HStack {
        if CustomPrice.load(for: profile.id) != nil {
          Button("Use List Price") { finish(nil) }
        }
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Save") {
          if let price { finish(CustomPrice(perGB: price, currencyCode: currency.uppercased())) }
        }
        .keyboardShortcut(.defaultAction)
        .disabled(price.map { $0 <= 0 } ?? true || currency.count != 3)
      }
      .padding(20)
    }
    .frame(width: 440)
  }

  private func finish(_ price: CustomPrice?) {
    CustomPrice.save(price, for: profile.id)
    dismiss()
    saved()
  }
}
