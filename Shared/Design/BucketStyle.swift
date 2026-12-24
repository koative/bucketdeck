import SwiftUI

/// The colour a bucket keeps everywhere it appears: its card, its sidebar row, its header.
enum BucketHue: CaseIterable {
  case blue, indigo, violet, magenta, coral, amber, green, teal

  /// The same name gives the same colour on every device and launch, so nothing has to be stored.
  init(_ bucket: String) {
    let hash = bucket.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
    self = Self.allCases[Int(hash % UInt32(Self.allCases.count))]
  }

  /// Dark enough for white text on the lighter end of the card.
  var color: Color {
    switch self {
    case .blue: Color(.displayP3, red: 0.06, green: 0.42, blue: 0.92)
    case .indigo: Color(.displayP3, red: 0.31, green: 0.29, blue: 0.85)
    case .violet: Color(.displayP3, red: 0.51, green: 0.25, blue: 0.82)
    case .magenta: Color(.displayP3, red: 0.77, green: 0.17, blue: 0.52)
    case .coral: Color(.displayP3, red: 0.82, green: 0.26, blue: 0.20)
    case .amber: Color(.displayP3, red: 0.68, green: 0.40, blue: 0.02)
    case .green: Color(.displayP3, red: 0.10, green: 0.52, blue: 0.28)
    case .teal: Color(.displayP3, red: 0.02, green: 0.48, blue: 0.56)
    }
  }

  /// For symbols and bars on the window's own background, where the cover's colour is too dark in dark mode.
  func tint(in scheme: ColorScheme) -> Color {
    scheme == .dark ? color.mix(with: .white, by: 0.3) : color
  }
}

/// The outline of the icon's bucket: an open U with a round bottom, as wide as `rect`.
struct BucketBand: Shape {
  /// The band's thickness as a share of its width.
  var thickness: CGFloat = 0.16

  func path(in rect: CGRect) -> Path {
    let width = rect.width * thickness
    let radius = (rect.width - width) / 2
    let left = rect.minX + width / 2
    var line = Path()
    line.move(to: CGPoint(x: left, y: rect.minY))
    line.addLine(to: CGPoint(x: left, y: rect.maxY - width / 2 - radius))
    line.addArc(
      center: CGPoint(x: rect.midX, y: rect.maxY - width / 2 - radius), radius: radius,
      startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
    line.addLine(to: CGPoint(x: left + 2 * radius, y: rect.minY))
    return line.strokedPath(StrokeStyle(lineWidth: width))
  }
}

/// The Bucketdeck mark: the app icon's bucket and its fan of cards, in the current foreground style.
struct BucketMark: View {
  var showsCards = true

  var body: some View {
    Canvas { context, size in
      // Drawn in the icon's own coordinates; brand/mark holds the same shape as SVG.
      let scale = size.width / 744
      context.scaleBy(x: scale, y: scale)
      context.translateBy(x: -140, y: -128)
      let aboveRim = Path(CGRect(x: 0, y: 0, width: 1024, height: 446))
      let card = Path(
        roundedRect: CGRect(x: 347, y: 140, width: 330, height: 560), cornerRadius: 62, style: .circular)
      let gap = Path(roundedRect: CGRect(x: 323, y: 110, width: 378, height: 640), cornerRadius: 78)
      for angle in showsCards ? [-17.0, 17] : [] {
        let turn = CGAffineTransform(translationX: 512, y: 900).rotated(by: angle * .pi / 180)
          .translatedBy(x: -512, y: -900)
        context.opacity = 0.5
        context.fill(card.applying(turn).intersection(aboveRim).subtracting(gap), with: .foreground)
      }
      context.opacity = 0.8
      if showsCards { context.fill(card.offsetBy(dx: 0, dy: -6).intersection(aboveRim), with: .foreground) }
      context.opacity = 1
      let bucket = UnevenRoundedRectangle(
        topLeadingRadius: 46, bottomLeadingRadius: 308, bottomTrailingRadius: 308, topTrailingRadius: 46)
      context.fill(bucket.path(in: CGRect(x: 204, y: 474, width: 616, height: 418)), with: .foreground)
    }
    .aspectRatio(744 / 770, contentMode: .fit)
    .accessibilityHidden(true)
  }
}

/// A bucket's cover: its colour, with two nested bucket outlines running off the trailing edge.
struct BucketCover: View {
  let hue: BucketHue
  /// How far the inner band has moved, which gives the cover depth under the pointer.
  var shift = CGSize.zero

  init(_ bucket: String, shift: CGSize = .zero) {
    self.init(hue: BucketHue(bucket), shift: shift)
  }

  init(hue: BucketHue, shift: CGSize = .zero) {
    self.hue = hue
    self.shift = shift
  }

  var body: some View {
    GeometryReader { proxy in
      let height = proxy.size.height
      // The whole pattern shows, except where it runs off the trailing edge.
      let size = min(proxy.size.width * 0.9, height * 1.55)
      // Both bands hang from the same line.
      ZStack(alignment: .top) {
        BucketBand(thickness: 0.14).fill(.white.opacity(0.10))
          .frame(width: size, height: size * 0.68)
          .offset(x: shift.width * 0.4, y: shift.height * 0.4)
        BucketBand(thickness: 0.23).fill(.white.opacity(0.16))
          .frame(width: size * 0.61, height: size * 0.48)
          .offset(shift)
      }
      .position(x: proxy.size.width - size * 0.36, y: size * 0.34 - height * 0.12)
    }
    .background {
      hue.color.overlay(
        LinearGradient(
          colors: [.white.opacity(0.06), .black.opacity(0.14)], startPoint: .top, endPoint: .bottom))
    }
    .clipped()
    .accessibilityHidden(true)
  }
}

/// A white symbol on a small tile of colour.
struct SymbolTile: View {
  let symbol: String
  let color: Color
  var size: CGFloat = 20

  var body: some View {
    Image(systemName: symbol)
      .font(.system(size: size * 0.5, weight: .semibold))
      .foregroundStyle(.white)
      .frame(width: size, height: size)
      .background(color.gradient, in: .rect(cornerRadius: size * 0.28, style: .continuous))
      .accessibilityHidden(true)
  }
}

/// A bucket's colour as a small tile, for rows and lists.
struct BucketTile: View {
  let bucket: String
  var symbol = "shippingbox.fill"
  var size: CGFloat = 20

  var body: some View {
    SymbolTile(symbol: symbol, color: BucketHue(bucket).color, size: size)
  }
}
