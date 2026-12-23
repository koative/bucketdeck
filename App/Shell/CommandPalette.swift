import BucketdeckCore
import SwiftUI

/// ⌘K: go to any connection, bucket, folder or listed file, or run a command, by typing part of its name.
struct CommandPalette: View {
  struct Item: Identifiable {
    let id: String
    let title: String
    var subtitle = ""
    let symbol: String
    var shortcut = ""
    /// The colour of its tile; commands have none.
    var color: Color?
    let run: @MainActor () -> Void
  }

  @Bindable var browser: BrowserController
  @Environment(\.openWindow) private var openWindow
  @Environment(\.openSettings) private var openSettings
  @State private var query = ""
  @State private var selected = 0
  @FocusState private var isFocused: Bool

  private var model: AppModel { browser.model }

  var body: some View {
    let items = results
    ZStack(alignment: .top) {
      Color.black.opacity(0.14)
        .ignoresSafeArea()
        .contentShape(.rect)
        .onTapGesture { close() }
        .accessibilityHidden(true)
      VStack(spacing: 0) {
        HStack(spacing: 10) {
          Image(systemName: "magnifyingglass")
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
          TextField("Go to a folder or run a command", text: $query)
            .textFieldStyle(.plain)
            .focused($isFocused)
            .onSubmit { run(items) }
            .onKeyPress(.downArrow) { move(1, items.count) }
            .onKeyPress(.upArrow) { move(-1, items.count) }
            .onKeyPress(.escape) {
              close()
              return .handled
            }
        }
        .font(.title2)
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        Divider()
        if items.isEmpty {
          Text("Nothing matches “\(query)”.")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(24)
        } else {
          list(items)
        }
      }
      .frame(width: 640)
      .glassEffect(.regular, in: .rect(cornerRadius: 24))
      .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
      .padding(.top, 72)
      .accessibilityAddTraits(.isModal)
    }
    .onAppear { isFocused = true }
    .onChange(of: query) { selected = 0 }
  }

  private func list(_ items: [Item]) -> some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(spacing: 2) {
          ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            Button {
              selected = index
              run(items)
            } label: {
              row(item, isSelected: index == selected)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(index == selected ? .isSelected : [])
            .id(index)
          }
        }
        .padding(10)
      }
      .frame(maxHeight: 420)
      .fixedSize(horizontal: false, vertical: true)
      .onChange(of: selected) { proxy.scrollTo(selected) }
    }
  }

  private func row(_ item: Item, isSelected: Bool) -> some View {
    HStack(spacing: 12) {
      if let color = item.color {
        SymbolTile(symbol: item.symbol, color: color, size: 28)
      } else {
        Image(systemName: item.symbol)
          .frame(width: 28, height: 28)
          .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
          .background(.quaternary, in: .rect(cornerRadius: 8, style: .continuous))
          .accessibilityHidden(true)
      }
      Text(item.title)
        .lineLimit(1)
        .truncationMode(.middle)
      Text(item.subtitle)
        .lineLimit(1)
        .truncationMode(.middle)
        .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
      Spacer(minLength: 8)
      Text(item.shortcut)
        .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.tertiary))
    }
    .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 14))
    .contentShape(.rect)
  }

  private func move(_ offset: Int, _ count: Int) -> KeyPress.Result {
    guard count > 0 else { return .handled }
    selected = (selected + offset + count) % count
    return .handled
  }

  private func run(_ items: [Item]) {
    guard items.indices.contains(selected) else { return }
    // Closed first, so a command that opens a sheet isn't covered by the palette.
    close()
    items[selected].run()
  }

  private func close() { browser.showsPalette = false }

  // MARK: Items

  private var results: [Item] {
    let text = query.trimmingCharacters(in: .whitespaces)
    if S3Location(link: text) != nil {
      return [
        Item(id: "link", title: "Go to \(text)", symbol: "link") { model.openLink(text) }
      ]
    }
    let all = places + commands
    guard !text.isEmpty else { return Array(all.prefix(14)) }
    return
      (all + bucketsElsewhere + files)
      .compactMap { item in Self.score(item.title, query: text).map { (item, $0) } }
      .sorted { $0.1 > $1.1 }
      .prefix(40).map(\.0)
  }

  private var places: [Item] {
    func location(_ location: S3Location, _ kind: String) -> Item {
      Item(
        id: "\(kind) \(location.displayString)", title: location.displayName,
        subtitle: location.displayString,
        symbol: kind == "favorite"
          ? "star.fill" : location.prefix.isEmpty ? "shippingbox.fill" : "folder.fill",
        color: BucketHue(location.bucket).color
      ) { model.open(location) }
    }
    let recents = model.recents.filter { !model.isFavorite($0) && !$0.prefix.isEmpty }.prefix(4)
    return model.favorites.map { location($0, "favorite") } + recents.map { location($0, "recent") }
      + model.buckets.compactMap { try? S3Location(bucket: $0) }.map { location($0, "bucket") }
      + model.profiles.map { profile in
        Item(
          id: profile.id.uuidString, title: profile.name, subtitle: profile.provider.title,
          symbol: profile.provider.symbol, color: profile.provider.tint
        ) { model.selectProfile(profile.id) }
      }
  }

  /// Buckets the other connections listed last time.
  private var bucketsElsewhere: [Item] {
    model.profiles.filter { $0.id != model.selectedProfileID }.flatMap { profile in
      model.lastListedBuckets(profile.id).compactMap { try? S3Location(bucket: $0) }.map { bucket in
        Item(
          id: "bucket \(profile.id) \(bucket.bucket)", title: bucket.bucket, subtitle: profile.name,
          symbol: "shippingbox.fill", color: BucketHue(bucket.bucket).color
        ) { model.open(bucket, inProfile: profile.id) }
      }
    }
  }

  private var files: [Item] {
    browser.rows().prefix(2000).map { row in
      Item(
        id: "row \(row.id.isFolder) \(row.fullKey)", title: row.name, subtitle: row.kindLabel,
        symbol: row.symbol, color: FileKind(name: row.name, isFolder: row.isFolder).color
      ) {
        if row.isFolder { browser.open(row.id) } else { browser.showInfo([row.id]) }
      }
    }
  }

  private var commands: [Item] {
    var items: [Item] = []
    if let folder = model.browser.location.flatMap({ _ in browser.folderTarget }),
      let id = model.selectedProfileID
    {
      let target = InsightTarget(profileID: id, location: folder)
      items = [
        Item(id: "overview", title: "Storage Overview", subtitle: folder.displayName, symbol: "chart.pie") {
          openWindow(id: "storage-overview", value: target)
        },
        Item(
          id: "compare", title: "Compare with Local Folder", subtitle: folder.displayName,
          symbol: "arrow.left.arrow.right.square"
        ) { openWindow(id: "backup-verify", value: target) },
        Item(id: "deleted", title: "Show Deleted Files", symbol: "trash", shortcut: "⇧⌘.") {
          browser.historyMode = .deleted
        },
        Item(id: "asof", title: "Browse As Of a Date", symbol: "clock.arrow.circlepath") {
          browser.showsAsOfSheet = true
        },
        Item(id: "download", title: "Download This Folder", symbol: "arrow.down.to.line") {
          browser.downloadFolder(folder)
        },
      ]
      if browser.canModify {
        items += [
          Item(id: "upload", title: "Upload Files", symbol: "arrow.up.to.line", shortcut: "⌘U") {
            browser.uploadFiles()
          },
          Item(id: "folder", title: "New Folder", symbol: "folder.badge.plus", shortcut: "⇧⌘N") {
            browser.requestNewFolder()
          },
        ]
      }
    }
    if model.selectedProfile?.allowsChanges == true {
      items.append(
        Item(id: "bucket", title: "New Bucket", symbol: "shippingbox") { browser.showsNewBucket = true })
    }
    #if PRO
      items.append(
        Item(id: "backups", title: "Backups", symbol: "clock.arrow.2.circlepath") {
          openWindow(id: "backups")
        })
    #endif
    return items + [
      Item(id: "connection", title: "New Connection", symbol: "plus.circle", shortcut: "⌘N") {
        browser.editorTarget = EditorTarget(profile: nil)
      },
      Item(id: "settings", title: "Settings", symbol: "gearshape", shortcut: "⌘,") { openSettings() },
    ]
  }

  /// How well `title` matches: whole-name start, then a word's start, then anywhere, then its letters in order.
  /// Nil when it doesn't.
  nonisolated static func score(_ title: String, query: String) -> Int? {
    let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    if let range = title.range(of: query, options: options) {
      if range.lowerBound == title.startIndex { return 1000 - title.count }
      let before = title[title.index(before: range.lowerBound)]
      return (before.isLetter || before.isNumber ? 500 : 750) - title.count
    }
    var rest = title.folding(options: options, locale: nil)[...]
    for character in query.folding(options: options, locale: nil) where !character.isWhitespace {
      guard let index = rest.firstIndex(of: character) else { return nil }
      rest = rest[rest.index(after: index)...]
    }
    return 250 - title.count
  }
}
