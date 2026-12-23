import BucketdeckCore
import SwiftUI

/// Every connection as a deck of its buckets.
struct DeckView: View {
  @Binding var path: [InsightTarget]
  @Environment(Library.self) private var library
  @Environment(\.horizontalSizeClass) private var width
  @ScaledMetric(relativeTo: .title3) private var scale = 1.0
  @State private var sheet: Sheet?
  @Namespace private var zoom

  private enum Sheet: Identifiable {
    case settings, add
    case edit(ConnectionProfile)

    var id: String {
      switch self {
      case .settings: "settings"
      case .add: "add"
      case .edit(let profile): profile.id.uuidString
      }
    }
  }

  var body: some View {
    NavigationStack(path: $path) {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 34) {
          pinned
          ForEach(library.app.profiles) { profile in
            VStack(alignment: .leading, spacing: 14) {
              header(profile)
              deck(profile)
            }
          }
        }
        .padding(.horizontal)
        .padding(.bottom, 24)
      }
      .refreshable { await library.refresh() }
      .navigationTitle("Buckets")
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button("Add Connection", systemImage: "plus") { sheet = .add }
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
          Button("Settings", systemImage: "gearshape") { sheet = .settings }
        }
      }
      .navigationDestination(for: InsightTarget.self) { target in
        FolderView(target: target, app: library.app)
          // A link can put another folder where one is open; without this the old one would stay on screen.
          .id(target)
          .navigationTransition(.zoom(sourceID: target, in: zoom))
      }
    }
    .sheet(item: $sheet) { sheet in
      switch sheet {
      case .settings: MobileSettings()
      case .add: ConnectionForm(profile: nil)
      case .edit(let profile): ConnectionForm(profile: profile)
      }
    }
  }

  private func header(_ profile: ConnectionProfile) -> some View {
    Button {
      sheet = .edit(profile)
    } label: {
      HStack(spacing: 10) {
        ProviderBadge(provider: profile.provider, size: 30)
        VStack(alignment: .leading, spacing: 1) {
          Text(profile.name).font(.headline).foregroundStyle(.primary)
          Text(profile.isDemo ? "Sample files" : profile.provider.title)
            .font(.subheadline).foregroundStyle(.secondary)
        }
        Spacer()
        if !profile.allowsChanges {
          Label("Read-only", systemImage: "lock.fill")
            .font(.caption.weight(.medium)).foregroundStyle(.secondary)
        }
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityHint("Edits this connection")
  }

  @ViewBuilder private func deck(_ profile: ConnectionProfile) -> some View {
    switch library.buckets[profile.id] ?? .loading {
    case .loading:
      RoundedRectangle(cornerRadius: BucketCard.radius, style: .continuous)
        .fill(.quaternary)
        .frame(height: BucketCard.peek)
        .overlay { ProgressView() }
    case .failed(let failure):
      ProblemView(failure: failure) { Task { await library.refresh(profile) } }
    case .loaded(let names) where names.isEmpty:
      Text("No buckets here yet.").foregroundStyle(.secondary)
    case .loaded(let names):
      if width == .regular {
        // There is room to lay the deck out.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 16)], spacing: 16) {
          cards(names, profile)
        }
      } else {
        LazyVStack(spacing: (BucketCard.peek - BucketCard.height) * scale) { cards(names, profile) }
      }
    }
  }

  private func cards(_ names: [String], _ profile: ConnectionProfile) -> some View {
    ForEach(names, id: \.self) { name in
      if let target = library.home(name, in: profile) {
        NavigationLink(value: target) {
          BucketCard(name: name, facts: library.facts(name, in: profile.id))
        }
        .buttonStyle(CardButtonStyle())
        .matchedTransitionSource(id: target, in: zoom) {
          $0.clipShape(.rect(cornerRadius: BucketCard.radius, style: .continuous))
        }
      }
    }
  }

  @ViewBuilder private var pinned: some View {
    let targets = library.app.profiles.flatMap { profile in
      profile.favorites.map { InsightTarget(profileID: profile.id, location: $0) }
    }
    if !targets.isEmpty {
      VStack(alignment: .leading, spacing: 12) {
        Text("Pinned").font(.headline)
        ScrollView(.horizontal) {
          HStack(spacing: 10) {
            ForEach(targets, id: \.self) { target in
              NavigationLink(value: target) {
                VStack(alignment: .leading, spacing: 10) {
                  Image(systemName: target.location.prefix.isEmpty ? "shippingbox.fill" : "folder.fill")
                    .font(.title2)
                    .foregroundStyle(BucketHue(target.location.bucket).color)
                  VStack(alignment: .leading, spacing: 2) {
                    Text(target.location.displayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(target.location.bucket).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                  }
                }
                .padding(14)
                .frame(width: 156 * min(scale, 1.7), alignment: .leading)
                .background(.fill.tertiary, in: .rect(cornerRadius: 20, style: .continuous))
              }
              .buttonStyle(.plain)
            }
          }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
      }
    }
  }
}

/// Presses in like a physical card.
private struct CardButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.975 : 1)
      .animation(.snappy(duration: 0.2), value: configuration.isPressed)
  }
}

struct BucketCard: View {
  static let height: CGFloat = 216
  /// What stays visible of a card under the next one.
  static let peek: CGFloat = 88
  static let radius: CGFloat = 26

  let name: String
  let facts: BucketMeasure?
  @ScaledMetric(relativeTo: .title3) private var scale = 1.0
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let header =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
    VStack(alignment: .leading, spacing: 0) {
      header {
        Text(name)
          .font(.title3.weight(.semibold))
          .lineLimit(1)
          .truncationMode(.middle)
        if !typeSize.isAccessibilitySize { Spacer(minLength: 12) }
        if let price = facts?.price {
          Text("\(price)/mo").font(.subheadline.weight(.medium)).monospacedDigit()
        }
      }
      Text(facts?.line ?? "Not measured yet")
        .font(.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .opacity(0.85)
        .padding(.top, 4)
      Spacer()
      if let facts, !facts.kinds.isEmpty {
        CoverBar(kinds: facts.kinds)
      }
    }
    .foregroundStyle(.white)
    .padding(20)
    .frame(height: Self.height * scale)
    .frame(maxWidth: .infinity)
    .background { BucketCover(name) }
    .clipShape(.rect(cornerRadius: Self.radius, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        .strokeBorder(.white.opacity(0.18), lineWidth: 1)
    }
    .contentShape(.rect(cornerRadius: Self.radius, style: .continuous))
    .shadow(color: .black.opacity(0.18), radius: 10, y: -2)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(name), \(facts?.line ?? "not measured yet")")
  }
}

/// What a bucket is made of, in white on its cover.
private struct CoverBar: View {
  let kinds: [BucketMeasure.Share]

  var body: some View {
    let total = Double(kinds.reduce(0) { $0 + $1.bytes })
    // Slivers below half a percent can't be seen, and a legend for them would only confuse.
    let shown = Array(kinds.filter { Double($0.bytes) / total >= 0.005 }.prefix(4))
    VStack(alignment: .leading, spacing: 10) {
      GeometryReader { proxy in
        let room = proxy.size.width - CGFloat(shown.count - 1) * 3
        let sum = Double(shown.reduce(0) { $0 + $1.bytes })
        HStack(spacing: 3) {
          ForEach(Array(shown.enumerated()), id: \.element.kind) { index, share in
            Capsule().fill(.white.opacity(1 - Double(index) * 0.22))
              .frame(width: max(4, room * Double(share.bytes) / sum))
          }
        }
      }
      .frame(height: 7)
      HStack(spacing: 14) {
        ForEach(shown.prefix(3), id: \.kind) { share in
          Label {
            Text(share.kind)
          } icon: {
            Image(systemName: FileKind(title: share.kind)?.symbol ?? "doc")
          }
          .labelStyle(.titleAndIcon)
        }
      }
      .font(.caption.weight(.medium))
      .lineLimit(1)
    }
    .accessibilityHidden(true)
  }
}

/// What went wrong, and a way to try again.
struct ProblemView: View {
  let failure: S3Failure
  var retry: (() -> Void)?

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Label(failure.message, systemImage: "exclamationmark.triangle.fill")
        .foregroundStyle(.primary, .orange)
        .font(.subheadline)
      if let detail = failure.technicalDetail {
        Text(detail).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
      }
      if let retry { Button("Try Again", action: retry).buttonStyle(.bordered) }
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.fill.tertiary, in: .rect(cornerRadius: 20, style: .continuous))
  }
}
