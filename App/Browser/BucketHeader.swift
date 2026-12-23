import BucketdeckCore
import SwiftUI

/// The top of the browser: the open folder on its bucket's cover, which runs on under the toolbar and the sidebar.
struct BucketHeader: View {
  let location: S3Location
  /// "3 folders · 12 files"; nil while there is nothing to count.
  let count: String?
  let browser: BrowserController

  /// Below the toolbar. Fixed, so the inspector's header next to it lines up.
  static let height: CGFloat = 72

  @Environment(\.colorScheme) private var colorScheme

  private var model: AppModel { browser.model }

  var body: some View {
    let isFavorite = model.isFavorite(location)
    HStack(alignment: .bottom, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        if let parent = location.parent {
          LocationPath(location: parent, browser: browser)
        } else if let profile = model.selectedProfile {
          Text(verbatim: "\(profile.name) · \(profile.provider.title)")
            .lineLimit(1)
        }
        HStack(alignment: .firstTextBaseline, spacing: 12) {
          Text(location.displayName)
            .font(.system(.largeTitle, weight: .bold))
            .lineLimit(1)
            .truncationMode(.middle)
            .help(location.displayString)
            .contextMenu { FolderMenuItems(location: location, browser: browser) }
            .accessibilityAddTraits(.isHeader)
          if let count {
            // Whole or not at all: a cut-off count says nothing.
            ViewThatFits(in: .horizontal) {
              Text(count)
                .monospacedDigit()
                .lineLimit(1)
                .contentTransition(.numericText())
              Color.clear.frame(width: 0, height: 0)
            }
            .layoutPriority(-1)
          }
          if model.isConnecting || model.browser.isLoading {
            ProgressView()
              .controlSize(.small)
              .accessibilityLabel("Loading")
          }
        }
      }
      Spacer(minLength: 8)
      GlassEffectContainer(spacing: 8) {
        HStack(spacing: 8) {
          if !location.prefix.isEmpty {
            Button {
              browser.goToEnclosingFolder()
            } label: {
              Label("Enclosing Folder", systemImage: "chevron.up")
            }
            .help("Enclosing Folder (⌘↑)")
          }
          Button {
            browser.toggleFavorite(location)
          } label: {
            Label(
              isFavorite ? "Remove from Favorites" : "Add to Favorites",
              systemImage: isFavorite ? "star.fill" : "star"
            )
            .contentTransition(.symbolEffect(.replace))
          }
          .help(isFavorite ? "Remove from Favorites (⌃⌘T)" : "Add to Favorites (⌃⌘T)")
          Menu {
            FolderMenuItems(location: location, browser: browser)
          } label: {
            Label("Folder Actions", systemImage: "ellipsis")
          }
          .menuStyle(.button)
          .menuIndicator(.hidden)
          .fixedSize()
          .help("Folder actions")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
      }
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 20)
    .padding(.bottom, 14)
    .frame(height: Self.height, alignment: .bottom)
    .environment(\.colorScheme, .dark)
    .background {
      BucketCover(location.bucket)
        // The past looks faded, so nobody takes it for the current files.
        .saturation(browser.historyMode == nil ? 1 : 0.25)
        // In light mode the colour would wash out the sidebar's text.
        .backgroundExtensionEffect(isEnabled: colorScheme == .dark)
        .ignoresSafeArea(edges: .top)
    }
  }
}

/// The path to a folder. Every folder in it is a button; narrow windows fold the middle into a menu.
struct LocationPath: View {
  let location: S3Location
  let browser: BrowserController

  /// Ancestor the current drag is over; dropping there moves items up (or uploads Finder files there).
  @State private var dropTarget: S3Location?

  var body: some View {
    // `parent` cuts at "/" scalars, so each ancestor is a byte-exact prefix of this location.
    let path = Array(sequence(first: location, next: \.parent).reversed())
    ViewThatFits(in: .horizontal) {
      crumbs(path, folding: 0..<0)
      if path.count > 2 { crumbs(path, folding: 1..<path.count - 1) }
      crumbs(path, folding: 0..<path.count)
    }
  }

  private func crumbs(_ path: [S3Location], folding folded: Range<Int>) -> some View {
    HStack(spacing: 4) {
      ForEach(path.indices, id: \.self) { index in
        if index == folded.lowerBound || !folded.contains(index) {
          if folded.contains(index) {
            Menu {
              ForEach(path[folded], id: \.self) { folder in
                Button(folder.displayName, systemImage: folder.prefix.isEmpty ? "shippingbox" : "folder") {
                  browser.model.open(folder)
                }
              }
            } label: {
              Label("Enclosing Folders", systemImage: "ellipsis")
            }
            .labelStyle(.iconOnly)
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .fixedSize()
          } else {
            segment(path[index])
          }
          Image(systemName: "chevron.right")
            .imageScale(.small)
            .opacity(0.7)
            .accessibilityHidden(true)
        }
      }
    }
    .buttonStyle(.plain)
  }

  private func segment(_ folder: S3Location) -> some View {
    Button {
      browser.model.open(folder)
    } label: {
      Text(folder.displayName)
        .lineLimit(1)
        .truncationMode(.middle)
        .padding(.vertical, 2)
        .background {
          if dropTarget == folder {
            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.white.opacity(0.3)).padding(-3)
          }
        }
        .contentShape(.rect)
    }
    .pointerStyle(.link)
    .dropDestination(for: BrowserDrop.self, isEnabled: browser.canModify) { drops, _ in
      browser.accept(drops, into: folder)
    }
    .dropConfiguration { BrowserController.dropConfiguration($0) }
    .onDropSessionUpdated { session in
      if browser.canModify && session.phase.isOver {
        dropTarget = folder
      } else if dropTarget == folder {
        dropTarget = nil
      }
    }
    .help(folder.displayString)
    .contextMenu { FolderMenuItems(location: folder, browser: browser) }
  }
}
