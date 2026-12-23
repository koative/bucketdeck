import SwiftUI

/// The app icon's bucket as a live drawing: a glass bucket with cards standing in it, or an empty one.
struct BucketArt: View {
  struct Card {
    let hue: BucketHue
    let symbol: String
  }

  static let deck = [
    Card(hue: .coral, symbol: "play.fill"), Card(hue: .violet, symbol: "photo.fill"),
    Card(hue: .amber, symbol: "doc.text.fill"),
  ]

  /// Left, middle and right.
  var cards: [Card] = []
  var hue = BucketHue.blue
  var width: CGFloat = 96

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isOpen = false

  var body: some View {
    // Drawn in the icon's own coordinates, whose bucket is 616 wide and starts at 474.
    let scale = width / 616
    let bucket = UnevenRoundedRectangle(
      topLeadingRadius: 46 * scale, bottomLeadingRadius: 308 * scale, bottomTrailingRadius: 308 * scale,
      topTrailingRadius: 46 * scale, style: .continuous)
    ZStack(alignment: .bottom) {
      // The middle card stands in front of the other two.
      ForEach([0, 2, 1].filter(cards.indices.contains), id: \.self) { index in
        card(cards[index], side: CGFloat(index - 1), scale: scale)
          .rotationEffect(
            .degrees(isOpen ? Double(index - 1) * 17 : 0), anchor: UnitPoint(x: 0.5, y: 760 / 560)
          )
          .offset(y: -192 * scale + (isOpen ? 0 : 130 * scale))
          .scaleEffect(isOpen ? 1 : 0.9)
      }
      Color.clear
        .frame(width: width, height: 418 * scale)
        .glassEffect(.regular.tint(hue.color.opacity(0.55)), in: bucket)
        .overlay {
          bucket.strokeBorder(
            LinearGradient(
              colors: [.white.opacity(0.55), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom),
            lineWidth: max(1, 5 * scale))
        }
    }
    .frame(
      width: cards.isEmpty ? width : 744 * scale, height: (cards.isEmpty ? 418 : 764) * scale,
      alignment: .bottom
    )
    .accessibilityHidden(true)
    .onAppear {
      withAnimation(reduceMotion ? nil : .spring(duration: 0.75, bounce: 0.3).delay(0.2)) { isOpen = true }
    }
  }

  /// `side` is -1, 0 or 1; the outer cards show only their outer edge, so their symbols sit there.
  private func card(_ card: Card, side: CGFloat, scale: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: 62 * scale, style: .continuous)
    return Image(systemName: card.symbol)
      .font(.system(size: (side == 0 ? 130 : 84) * scale, weight: .semibold))
      .foregroundStyle(.white)
      .padding(.top, (side == 0 ? 96 : 70) * scale)
      .offset(x: side * 92 * scale)
      .frame(width: 330 * scale, height: 560 * scale, alignment: .top)
      .background(card.hue.color.gradient, in: shape)
      .overlay { shape.strokeBorder(.white.opacity(0.22), lineWidth: 1) }
      .shadow(color: .black.opacity(0.2), radius: 24 * scale, y: 10 * scale)
  }
}
