import BucketdeckCore
import SwiftUI

/// The top of a sheet or window: what it's about, on a cover that runs to its edges.
struct CoverHeader<Leading: View, Trailing: View>: View {
  let hue: BucketHue
  let title: String
  let subtitle: String
  let leading: Leading
  let trailing: Trailing

  init(
    hue: BucketHue, title: String, subtitle: String, @ViewBuilder leading: () -> Leading,
    @ViewBuilder trailing: () -> Trailing = { EmptyView() }
  ) {
    self.hue = hue
    self.title = title
    self.subtitle = subtitle
    self.leading = leading()
    self.trailing = trailing()
  }

  var body: some View {
    HStack(spacing: 14) {
      leading
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.title2.weight(.bold))
          .lineLimit(1)
          .truncationMode(.middle)
          .accessibilityAddTraits(.isHeader)
        Text(subtitle)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      trailing
    }
    .foregroundStyle(.white)
    .padding(20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .environment(\.colorScheme, .dark)
    .background { BucketCover(hue: hue).ignoresSafeArea(edges: .top) }
  }
}

extension CoverHeader where Leading == CoverSymbol {
  init(
    hue: BucketHue, symbol: String, title: String, subtitle: String,
    @ViewBuilder trailing: () -> Trailing = { EmptyView() }
  ) {
    self.init(hue: hue, title: title, subtitle: subtitle) {
      CoverSymbol(symbol: symbol)
    } trailing: {
      trailing()
    }
  }
}

/// A symbol for the front of a cover.
struct CoverSymbol: View {
  let symbol: String
  var size: CGFloat = 48

  var body: some View {
    Image(systemName: symbol)
      .font(.system(size: size * 0.46, weight: .semibold))
      .foregroundStyle(.white)
      .frame(width: size, height: size)
      .background(.white.opacity(0.2), in: .rect(cornerRadius: size * 0.26, style: .continuous))
      .accessibilityHidden(true)
  }
}

/// The picture of the file a sheet is about, for the front of its cover.
struct CoverArtwork: View {
  let object: ObjectSummary
  var versionID: String?

  var body: some View {
    BrowserArtwork(
      row: BrowserRow(object: object, parentPrefix: "", versionID: versionID), symbolSize: 26,
      showsVideoBadge: false
    )
    .frame(width: 72, height: 54)
    .background(.white.opacity(0.2))
    .clipShape(.rect(cornerRadius: 10, style: .continuous))
    .accessibilityHidden(true)
  }
}
