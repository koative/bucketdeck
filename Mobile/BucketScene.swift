import SwiftUI

/// The app icon come to life: files spring out of a bucket made of glass, and lean with a finger.
struct BucketScene: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isOpen = false
  @State private var lean = 0.0
  @State private var photos: [String: UIImage] = [:]

  /// From the back of the fan to the front. `shift` moves what the picture shows into the narrow card.
  private static let cards: [(name: String, kind: FileKind, angle: Double, shift: Double)] = [
    ("aw26-arches", .image, 32, 0), ("mix.wav", .audio, -32, 0), ("aw26-vases", .video, 17, 0),
    ("aw26-lamp", .image, -17, -108), ("aw26-headphones", .image, 0, 0),
  ]

  var body: some View {
    GeometryReader { proxy in
      let unit = min(proxy.size.width / 780, proxy.size.height / 800, 0.8)
      ZStack(alignment: .top) {
        ForEach(Array(Self.cards.enumerated()), id: \.element.name) { index, card in
          face(card.name, card.kind, shift: card.shift * unit)
            .frame(width: 280 * unit, height: 620 * unit)
            .clipShape(.rect(cornerRadius: 44 * unit, style: .continuous))
            .overlay {
              RoundedRectangle(cornerRadius: 44 * unit, style: .continuous)
                .strokeBorder(.white.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.22), radius: 22 * unit, y: 8 * unit)
            .offset(y: isOpen ? 40 * unit : 330 * unit)
            .rotationEffect(
              .degrees(isOpen ? card.angle * 0.78 + lean * (1 + Double(index) * 0.22) : 0),
              anchor: UnitPoint(x: 0.5, y: 1.19)
            )
            .animation(
              reduceMotion ? nil : .spring(duration: 0.85, bounce: 0.34).delay(0.2 + Double(index) * 0.07),
              value: isOpen)
        }
        Color.clear
          .frame(width: 520 * unit, height: 372 * unit)
          .glassEffect(
            .clear.tint(Color(.displayP3, red: 0.10, green: 0.50, blue: 1).opacity(0.36)),
            in: UnevenRoundedRectangle(
              topLeadingRadius: 42 * unit, bottomLeadingRadius: 260 * unit, bottomTrailingRadius: 260 * unit,
              topTrailingRadius: 42 * unit)
          )
          .offset(y: 390 * unit)
      }
      .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
      .contentShape(.rect)
      .gesture(
        DragGesture(minimumDistance: 4)
          .onChanged { drag in
            withAnimation(.interactiveSpring) { lean = max(-14, min(14, drag.translation.width / 14)) }
          }
          .onEnded { _ in withAnimation(.spring(duration: 0.7, bounce: 0.5)) { lean = 0 } })
    }
    .accessibilityHidden(true)
    .task {
      for card in Self.cards {
        guard let file = Bundle.main.url(forResource: card.name, withExtension: "jpg", subdirectory: "studio")
        else { continue }
        photos[card.name] = await UIImage(contentsOfFile: file.path)?
          .byPreparingThumbnail(ofSize: CGSize(width: 900, height: 600))
      }
      isOpen = true
    }
  }

  @ViewBuilder private func face(_ name: String, _ kind: FileKind, shift: Double) -> some View {
    ZStack {
      Rectangle().fill(kind.color.gradient)
      if let photo = photos[name] {
        // The fill must not widen the card, so the picture is laid over it.
        Color.clear.overlay {
          Image(uiImage: photo).resizable().scaledToFill().offset(x: shift)
        }
        .clipped()
      } else {
        Image(systemName: kind.symbol).font(.system(size: 34, weight: .semibold)).foregroundStyle(.white)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(16)
      }
      if kind == .video {
        Image(systemName: "play.fill").font(.title3).foregroundStyle(.white)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(18)
      }
    }
  }
}
