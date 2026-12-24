import AVKit
import BucketdeckCore
import SwiftUI
import UniformTypeIdentifiers

/// Inspector content that follows the selection: none, one item, or several.
struct InspectorPane: View {
  static let previewHeight: CGFloat = 216

  let rows: [BrowserRow]
  let browser: BrowserController

  var body: some View {
    let selected = rows.filter { browser.selection.contains($0.id) }
    if selected.count == 1 {
      // A fresh view per item and version, so nothing (details, a playing video) lingers.
      ObjectInspectorView(row: selected[0], browser: browser)
        .id([AnyHashable(selected[0].id), AnyHashable(selected[0].versionID)])
    } else {
      let files = selected.compactMap(\.object)
      let bytes = files.reduce(Int64.zero) { $0 + $1.size }
      VStack(spacing: 0) {
        InspectorHeader(browser: browser) {
          if !selected.isEmpty { RowFan(rows: Array(selected.prefix(3))) }
        }
        .frame(height: selected.isEmpty ? BucketHeader.height : InspectorPane.previewHeight)
        VStack(spacing: 4) {
          if selected.isEmpty {
            Text("Nothing selected").font(.title3.weight(.semibold))
            Text("Select a file or folder to see its details.").foregroundStyle(.secondary)
          } else {
            Text(countLabel(selected.count, "item")).font(.title3.weight(.semibold))
            if !files.isEmpty {
              Text("\(countLabel(files.count, "file")) · \(bytes.formatted(.byteCount(style: .file)))")
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
          }
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .padding(20)
        .frame(maxHeight: selected.isEmpty ? .infinity : nil)
        Spacer(minLength: 0)
      }
      .frame(maxWidth: .infinity)
    }
  }
}

/// The top of the inspector: a preview on the bucket's cover, which carries on under the toolbar like the header
/// next to it.
struct InspectorHeader<Content: View>: View {
  let browser: BrowserController
  @ViewBuilder let content: Content

  var body: some View {
    content
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .environment(\.colorScheme, .dark)
      .background {
        BucketHue(browser.model.browser.location?.bucket ?? "").color
          .overlay(Color.black.opacity(0.12))
          .ignoresSafeArea(edges: .top)
      }
  }
}

/// Several selected items as a small hand of pictures.
private struct RowFan: View {
  let rows: [BrowserRow]

  var body: some View {
    ZStack {
      ForEach(Array(rows.enumerated().reversed()), id: \.element.id) { index, row in
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        BrowserArtwork(row: row, showsVideoBadge: false)
          .frame(width: 150, height: 112)
          .background(Color(white: 0.16))
          .clipShape(shape)
          .overlay { shape.strokeBorder(.white.opacity(0.3), lineWidth: 1) }
          .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
          .rotationEffect(.degrees(Double(index) * 8), anchor: .bottomLeading)
          .offset(x: CGFloat(index) * 12)
      }
    }
    .accessibilityHidden(true)
  }
}

struct ObjectInspectorView: View {
  let row: BrowserRow
  let browser: BrowserController

  @State private var player: AVPlayer?
  @State private var playerFailure: String?

  private var model: AppModel { browser.model }
  private var canPlay: Bool { row.object != nil && InlinePlayerView.canPlay(row.fullKey) }
  private var isImage: Bool {
    UTType(filenameExtension: (row.fullKey as NSString).pathExtension)?.conforms(to: .image) == true
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        InspectorHeader(browser: browser) { artwork }
          .frame(height: InspectorPane.previewHeight)

        VStack(alignment: .leading, spacing: 24) {
          VStack(alignment: .leading, spacing: 4) {
            Text(row.name)
              .font(.title2.weight(.semibold))
              .lineLimit(2)
              .truncationMode(.middle)
              .textSelection(.enabled)
            HStack(spacing: 8) {
              Text([row.kindLabel, row.sizeLabel].compactMap { $0 }.joined(separator: " · "))
              if row.isDeleted { InspectorBadge("Deleted", tint: .red) }
            }
            .foregroundStyle(.secondary)
            if let object = row.object {
              actions(object).padding(.top, 14)
            }
          }

          InspectorSection("Details") {
            if browser.canModify, let object = row.object, row.versionID == nil, !row.isDeleted {
              Button("Edit…") { browser.requestEditMetadata(object) }
                .controlSize(.small)
                .help("Edit content headers, metadata and tags")
            }
          } content: {
            if let object = row.object {
              ObjectDetailsGrid(key: object.key, versionID: row.versionID, browser: browser) {
                uriField
                InspectorField("Size") { Text(Self.sizeText(object.size)) }
                if let date = object.lastModified {
                  InspectorField("Modified") {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                  }
                }
                if let eTag = object.eTag {
                  InspectorField("ETag") {
                    InspectorValue(
                      text: eTag.trimmingCharacters(in: CharacterSet(charactersIn: "\"")), monospaced: true)
                  }
                }
              }
            } else {
              InspectorGrid { uriField }
            }
          }

          if let object = row.object {
            // shortcut: range reads have no version parameter, so photo info shows for current files only.
            if isImage, row.versionID == nil {
              PhotoInfoSection(key: object.key, model: model)
            }
            VersionsSection(key: object.key, browser: browser)
          }
        }
        .padding(16)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .onDisappear(perform: stop)
  }

  @ViewBuilder private var uriField: some View {
    if let bucket = model.browser.location?.bucket {
      InspectorField("S3 URI") {
        InspectorValue(text: "s3://\(bucket)/\(row.fullKey)", monospaced: true)
      }
    }
  }

  /// "2.1 MB (2,097,152 bytes)"; small sizes are already exact.
  private static func sizeText(_ size: Int64) -> String {
    let rounded = size.formatted(.byteCount(style: .file))
    return size < 1000 ? rounded : "\(rounded) (\(size.formatted()) bytes)"
  }

  @ViewBuilder private var artwork: some View {
    if let player {
      InlinePlayerView(player: player)
    } else {
      let picture = BrowserArtwork(row: row, contentMode: .fit, symbolSize: 56, showsVideoBadge: !canPlay)
      picture
        .accessibilityLabel("Preview of \(row.name)")
        .overlay {
          if canPlay, let object = row.object {
            Button("Play", systemImage: "play.fill") { play(object) }
              .buttonStyle(.glass)
              .controlSize(.large)
          }
        }
        // The picture's own colours fill what its shape leaves empty, up under the toolbar.
        .background {
          BrowserArtwork(row: row, showsVideoBadge: false)
            .blur(radius: 30, opaque: true)
            .overlay(.black.opacity(0.35))
            .ignoresSafeArea(edges: .top)
            .accessibilityHidden(true)
        }
        .clipped(antialiased: false)
    }
  }

  private func actions(_ object: ObjectSummary) -> some View {
    let tooLarge = object.size > BrowserRow.previewLimit
    return VStack(alignment: .leading, spacing: 10) {
      // Widest layout that fits: every action titled, then only Download titled, then icons only.
      // Icon buttons keep their labels for VoiceOver and help tags.
      ViewThatFits(in: .horizontal) {
        actionButtons(object, tooLarge: tooLarge, secondaryTitled: true, primaryTitled: true)
        actionButtons(object, tooLarge: tooLarge, secondaryTitled: false, primaryTitled: true)
        actionButtons(object, tooLarge: tooLarge, secondaryTitled: false, primaryTitled: false)
      }
      .controlSize(.large)
      if let playerFailure {
        InspectorProblem(playerFailure)
          .font(.callout)
      } else if tooLarge && !canPlay {
        Text(
          "Quick Look is available for files up to \(BrowserRow.previewLimit.formatted(.byteCount(style: .memory)))."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
      } else if let failure = browser.previewFailure, failure.id == row.id {
        InspectorProblem(failure.message)
          .font(.callout)
      }
    }
  }

  private func actionButtons(
    _ object: ObjectSummary, tooLarge: Bool, secondaryTitled: Bool, primaryTitled: Bool
  ) -> some View {
    // Titled buttons share the width; an icon button stays compact unless every button is an icon.
    let allIcons = !secondaryTitled && !primaryTitled
    return HStack(spacing: 10) {
      if browser.preparingPreview?.id == object.id {
        Button {
          browser.cancelPreview()
        } label: {
          Label {
            Text("Cancel")
          } icon: {
            ProgressView().controlSize(.small)
          }
        }
        .actionStyle(titled: secondaryTitled, stretches: secondaryTitled || allIcons)
        .help("Preparing Quick Look… Click to cancel.")
      } else if tooLarge && canPlay {
        // Streams instead of downloading, so media above the Quick Look limit still opens.
        Button("Play", systemImage: "play.fill") { play(object) }
          .actionStyle(titled: secondaryTitled, stretches: secondaryTitled || allIcons)
          .help("Play")
          .disabled(player != nil)
      } else {
        Button("Quick Look", systemImage: "eye") { browser.quickLook(object, versionID: row.versionID) }
          .actionStyle(titled: secondaryTitled, stretches: secondaryTitled || allIcons)
          .help("Quick Look (Space)")
          .disabled(tooLarge)
      }
      Button("Download…", systemImage: "arrow.down.to.line") {
        browser.download(object, versionID: row.versionID)
      }
      .actionStyle(titled: primaryTitled, stretches: true)
      .buttonStyle(.glassProminent)
      .help("Download…")
      Button("Share Link…", systemImage: "square.and.arrow.up") {
        browser.shareTarget = ShareTarget(object: object, versionID: row.versionID)
      }
      .actionStyle(titled: false, stretches: allIcons)
      .help("Share Link…")
    }
    .buttonStyle(.glass)
  }

  /// Streams through a 1-hour presigned GET URL; nothing is downloaded to disk.
  private func play(_ object: ObjectSummary) {
    playerFailure = nil
    guard let source = model.downloadSource() else { return }
    if source.profile.isDemo {
      player = DemoRepository.bundledFile(forKey: object.key).map(AVPlayer.init(url:))
      player?.play()
      return
    }
    Task {
      do {
        let url = try await model.repository.presignedURL(
          profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: object.key,
          versionID: row.versionID, expiresIn: .seconds(3600), downloadFileName: nil)
        player = AVPlayer(url: url)
        player?.play()
      } catch {
        playerFailure = AppModel.failure(for: error).message
      }
    }
  }

  private func stop() {
    player?.pause()
    player = nil
  }
}

extension View {
  /// Inspector action button: titled or icon-only, optionally filling its share of the row.
  @ViewBuilder fileprivate func actionStyle(titled: Bool, stretches: Bool) -> some View {
    Group {
      if titled { self.labelStyle(.titleAndIcon) } else { self.labelStyle(.iconOnly) }
    }
    .buttonSizing(stretches ? .flexible : .fitted)
  }
}
