import BucketdeckCore
import SwiftUI

/// A connection's front page: its buckets as a deck of covers, then the folders opened lately.
struct ConnectionHomeView: View {
  let profile: ConnectionProfile
  let browser: BrowserController
  @AppStorage private var facts: Data?

  init(profile: ConnectionProfile, browser: BrowserController) {
    self.profile = profile
    self.browser = browser
    _facts = AppStorage(BucketFacts.key(profile.id))
  }

  private var model: AppModel { browser.model }

  /// A few buckets share the width; more fall into columns.
  private var columns: [GridItem] {
    model.buckets.count < 3
      ? model.buckets.map { _ in GridItem(.flexible(), spacing: 16) }
      : [GridItem(.adaptive(minimum: 260), spacing: 16)]
  }

  var body: some View {
    let facts = BucketFacts.load(facts)
    let recents = model.recents.filter { !model.isFavorite($0) && !$0.prefix.isEmpty }
    ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        header
        LazyVGrid(columns: columns, spacing: 16) {
          ForEach(model.buckets, id: \.self) { bucket in
            if let location = try? S3Location(bucket: bucket) {
              BucketCard(
                location: location, profile: profile, facts: facts[bucket],
                height: model.buckets.count == 1 ? 240 : 190, browser: browser)
            }
          }
        }
        places("Favorites", model.favorites)
        places("Recent", Array(recents.prefix(6)))
      }
      .padding(.horizontal, 28)
      .padding(.top, 12)
      .padding(.bottom, 32)
      .frame(maxWidth: 1180, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
  }

  private var header: some View {
    HStack(alignment: .center, spacing: 16) {
      ProviderBadge(provider: profile.provider, size: 52)
      VStack(alignment: .leading, spacing: 2) {
        Text(profile.name)
          .font(.system(.largeTitle, weight: .bold))
          .lineLimit(1)
          .accessibilityAddTraits(.isHeader)
        Text(about).foregroundStyle(.secondary)
      }
      Spacer(minLength: 12)
      if profile.allowsChanges {
        Button("New Bucket…", systemImage: "plus") { browser.showsNewBucket = true }
          .buttonStyle(.glass)
          .controlSize(.large)
      }
    }
  }

  private var about: String {
    let service = "\(profile.provider.title) · \(profile.region)"
    if profile.isDemo {
      return "\(service). Sample files in this Mac’s memory: try anything, quitting brings them back."
    }
    return profile.allowsChanges ? service : "\(service) · Read-only"
  }

  @ViewBuilder
  private func places(_ title: String, _ locations: [S3Location]) -> some View {
    if !locations.isEmpty {
      VStack(alignment: .leading, spacing: 12) {
        Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 12) {
          ForEach(locations, id: \.self) { location in
            Button {
              model.open(location)
            } label: {
              HStack(spacing: 12) {
                BucketTile(bucket: location.bucket, symbol: "folder.fill", size: 36)
                VStack(alignment: .leading, spacing: 1) {
                  Text(location.displayName).fontWeight(.medium)
                  Text(location.parent?.displayString.dropFirst(5) ?? "").foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .truncationMode(.middle)
              }
              .modifier(CardStyle())
            }
            .buttonStyle(.plain)
            .help(location.displayString)
            .contextMenu { FolderMenuItems(location: location, browser: browser) }
          }
        }
      }
    }
  }
}

/// One bucket of the deck: its cover, its name, and what was last measured in it.
private struct BucketCard: View {
  let location: S3Location
  let profile: ConnectionProfile
  let facts: BucketFacts?
  let height: CGFloat
  let browser: BrowserController

  @Environment(\.openWindow) private var openWindow
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var size = CGSize.zero
  /// Where the pointer is, from -1 to 1 on each axis; nil when it is elsewhere.
  @State private var pointer: CGSize?

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
    Button {
      browser.model.open(location)
    } label: {
      VStack(alignment: .leading, spacing: 4) {
        Spacer(minLength: 0)
        Text(location.bucket)
          .font(.title.weight(.bold))
          .lineLimit(2)
          .truncationMode(.middle)
          .multilineTextAlignment(.leading)
        if let facts {
          let isRecent = facts.measured.timeIntervalSinceNow > -86_400
          Text(
            "\(facts.bytes.formatted(.byteCount(style: .file))) in \(countLabel(facts.objects, "object"))"
              + (isRecent ? "" : ", \(facts.measured.formatted(.relative(presentation: .named)))")
          )
          .monospacedDigit()
          .lineLimit(1)
          KindBar(parts: facts.parts)
            .frame(height: 6)
            .padding(.top, 8)
        }
      }
      .foregroundStyle(.white)
      .padding(20)
      .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
      .background {
        BucketCover(
          location.bucket,
          shift: pointer.map { CGSize(width: $0.width * 14, height: $0.height * 10) } ?? .zero)
      }
      .clipShape(shape)
      .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 1) }
      .contentShape(shape)
      .shadow(color: .black.opacity(pointer == nil ? 0.12 : 0.24), radius: pointer == nil ? 6 : 18, y: 6)
      .scaleEffect(pointer == nil || reduceMotion ? 1 : 1.012)
    }
    .buttonStyle(.plain)
    .onGeometryChange(for: CGSize.self) {
      $0.size
    } action: {
      size = $0
    }
    .onContinuousHover { phase in
      withAnimation(.smooth(duration: 0.3)) {
        switch phase {
        case .active(let point):
          pointer =
            reduceMotion || size.width == 0
            ? .zero
            : CGSize(width: point.x / size.width * 2 - 1, height: point.y / size.height * 2 - 1)
        case .ended: pointer = nil
        }
      }
    }
    .help(
      facts.map {
        "\(location.displayString)\nMeasured \($0.measured.formatted(.relative(presentation: .named)))"
      }
        ?? location.displayString
    )
    .contextMenu {
      Button("Open") { browser.model.open(location) }
      Button("Storage Overview…") {
        openWindow(id: "storage-overview", value: InsightTarget(profileID: profile.id, location: location))
      }
      Divider()
      Button("Copy S3 URI") { browser.copy([location.displayString]) }
    }
  }
}

struct NewBucketSheet: View {
  let model: AppModel
  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var versioning = true
  @State private var isWorking = false
  @State private var failure: String?

  var body: some View {
    let problem = AppModel.bucketNameProblem(name)
    VStack(alignment: .leading, spacing: 0) {
      // The cover the bucket will have: its colour follows from the name.
      Text(name.isEmpty ? "New Bucket" : name)
        .font(.title.weight(.bold))
        .lineLimit(1)
        .truncationMode(.middle)
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .bottomLeading)
        .background { BucketCover(name) }
        .animation(.easeOut(duration: 0.2), value: name)
        .accessibilityAddTraits(.isHeader)
      Form {
        Section {
          TextField(text: $name, prompt: Text("my-project-files")) {
            Text("Name")
            Text("Others can see it in links, and it can’t be changed later.")
          }
          .disabled(isWorking)
          .onChange(of: name) { failure = nil }
          if let note = failure ?? (name.isEmpty ? nil : problem) { InspectorProblem(note) }
        }
        Section {
          Toggle(isOn: $versioning) {
            Text("Keep earlier versions")
            Text("Replaced and deleted files can be brought back. Their earlier versions are billed too.")
          }
          .disabled(isWorking)
        } footer: {
          // R2 has one region, "auto", which says nothing.
          let region = model.selectedProfile?.region ?? "auto"
          Text("The bucket is private.\(region == "auto" ? "" : " It is created in \(region).")")
            .foregroundStyle(.secondary)
        }
      }
      .formStyle(.grouped)
      .fixedSize(horizontal: false, vertical: true)
      HStack {
        if isWorking { ProgressView().controlSize(.small).accessibilityLabel("Creating") }
        Spacer()
        Button("Cancel") { dismiss() }
          .keyboardShortcut(.cancelAction)
        Button("Create Bucket") {
          isWorking = true
          Task {
            failure = await model.createBucket(named: name, versioning: versioning)
            isWorking = false
            if failure == nil { dismiss() }
          }
        }
        .keyboardShortcut(.defaultAction)
        .disabled(problem != nil || isWorking)
      }
      .padding(20)
    }
    .frame(width: 480)
  }
}
