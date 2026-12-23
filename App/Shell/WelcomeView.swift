import BucketdeckCore
import SwiftUI

/// The first thing a new user sees: pick a service to connect, or look around in sample files first.
struct WelcomeView: View {
  let browser: BrowserController
  @State private var failure: String?

  var body: some View {
    ScrollView {
      VStack(spacing: 36) {
        VStack(spacing: 24) {
          BucketArt(cards: BucketArt.deck, width: 210)
          VStack(spacing: 8) {
            Text("Welcome to Bucketdeck")
              .font(.system(.largeTitle, weight: .bold))
              .accessibilityAddTraits(.isHeader)
            Text("Browse, share and look after the files in your S3 storage, like any folder on your Mac.")
              .font(.title3)
              .foregroundStyle(.secondary)
              .multilineTextAlignment(.center)
          }
          VStack(spacing: 10) {
            Button("Look Around with Sample Files") { openSamples() }
              .buttonStyle(.glassProminent)
              .controlSize(.extraLarge)
            Text("No account needed. Change or delete anything; it all stays in this Mac’s memory.")
              .foregroundStyle(.secondary)
            if let failure { InspectorProblem(failure) }
          }
        }

        VStack(alignment: .leading, spacing: 12) {
          Text("Or connect your own storage")
            .font(.title3.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 12)], spacing: 12) {
            ForEach(ProviderPreset.allCases) { provider in
              Button {
                browser.editorTarget = EditorTarget(profile: nil, provider: provider)
              } label: {
                HStack(spacing: 12) {
                  ProviderBadge(provider: provider, size: 32)
                  Text(provider == .other ? "Self-hosted or other" : provider.title)
                    .fontWeight(.medium)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 34)
                .modifier(CardStyle())
              }
              .buttonStyle(.plain)
            }
          }
          Label(
            "Your keys stay in this Mac’s Keychain. There is no account and no tracking.",
            systemImage: "lock.fill"
          )
          .font(.callout)
          .foregroundStyle(.secondary)
          .padding(.top, 4)
        }
      }
      .frame(maxWidth: 720)
      .padding(32)
      .frame(maxWidth: .infinity)
    }
    .defaultScrollAnchor(.center)
  }

  private func openSamples() {
    Task {
      do {
        try await browser.model.openSamples()
      } catch {
        failure = AppModel.failure(for: error).message
      }
    }
  }
}

/// A clickable tile: quiet fill, slightly stronger under the pointer.
struct CardStyle: ViewModifier {
  @State private var isHovered = false

  func body(content: Content) -> some View {
    content
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(isHovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.quinary), in: shape)
      .overlay { shape.strokeBorder(.separator.opacity(0.6), lineWidth: 0.5) }
      .contentShape(shape)
      .onHover { isHovered = $0 }
      .animation(.easeOut(duration: 0.12), value: isHovered)
  }

  private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }
}
