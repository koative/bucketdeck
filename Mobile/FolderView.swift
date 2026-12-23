import BucketdeckCore
import PhotosUI
import SwiftUI

struct FolderView: View {
  enum Layout: String { case gallery, list }

  private enum Panel: Identifiable {
    case info(BrowserRow)
    case link(BrowserRow)
    case move([BrowserRow])

    var id: String {
      switch self {
      case .info(let row): "info \(row.fullKey)"
      case .link(let row): "link \(row.fullKey)"
      case .move: "move"
      }
    }
  }

  @State private var model: FolderModel
  @Environment(Library.self) private var library
  @Environment(TransferCenter.self) private var transfers
  @AppStorage("folderSort") private var sort = FolderSort.name
  @AppStorage("folderLayout") private var layout = Layout.gallery

  @State private var isSelecting = false
  @State private var selection: Set<BrowserRow.ID> = []
  @State private var preview: PreviewStart?
  @State private var shownInPreview: BrowserRow.ID?
  @State private var panel: Panel?
  @State private var renaming: BrowserRow?
  @State private var deleting: [BrowserRow] = []
  @State private var createsFolder = false
  @State private var newName = ""
  @State private var picksPhotos = false
  @State private var picksFiles = false
  @State private var photos: [PhotosPickerItem] = []
  @State private var showsTitle = false
  @State private var problem: String?
  @Namespace private var zoom

  init(target: InsightTarget, app: AppModel) {
    _model = State(initialValue: FolderModel(target: target, app: app))
  }

  private struct PreviewStart: Identifiable, Hashable { let id: BrowserRow.ID }

  private var target: InsightTarget { model.target }
  private var isRoot: Bool { target.location.prefix.isEmpty }
  private var tint: Color { BucketHue(target.location.bucket).color }

  var body: some View {
    let rows = model.rows(sort: sort)
    let all = rows.folders + rows.files
    let chosen = all.filter { selection.contains($0.id) }
    ScrollView {
      VStack(spacing: 0) {
        if isRoot { cover }
        content(folders: rows.folders, files: rows.files)
          .padding(.top, 18)
          .padding(.bottom, 28)
      }
    }
    .ignoresSafeArea(edges: isRoot ? .top : [])
    .onScrollGeometryChange(for: Bool.self) {
      $0.contentOffset.y + $0.contentInsets.top > 150
    } action: {
      _, scrolled in
      withAnimation(.snappy(duration: 0.2)) { showsTitle = scrolled }
    }
    .navigationTitle(isRoot && !showsTitle ? "" : target.location.displayName)
    .navigationSubtitle(isRoot ? "" : subtitle)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar { toolbar(all: all, chosen: chosen) }
    .toolbarTitleMenu { if !isSelecting { ancestors } }
    .navigationBarBackButtonHidden(isSelecting)
    .toolbarVisibility(isSelecting || model.moment != nil ? .hidden : .automatic, for: .tabBar)
    .safeAreaBar(edge: .bottom) {
      if model.moment != nil { TimeScrubber(model: model) }
    }
    .task { if model.source == nil { await model.load() } }
    .refreshable { await model.load() }
    .onChange(of: transfers.changes) { Task { await model.reload() } }
    .onChange(of: photos) {
      guard !photos.isEmpty else { return }
      transfers.upload(photos, into: target)
      photos = []
    }
    .navigationDestination(item: $preview) { start in
      if let source = model.source {
        PreviewPager(
          rows: rows.files, start: start.id, source: source, target: target, shown: $shownInPreview
        )
        .navigationTransition(.zoom(sourceID: shownInPreview ?? start.id, in: zoom))
      }
    }
    .sheet(item: $panel) { panel in
      if let source = model.source {
        switch panel {
        case .info(let row): ItemInfo(row: row, source: source, target: target)
        case .link(let row): ShareLinkSheet(row: row, source: source)
        case .move(let rows): MoveSheet(rows: rows, target: target) { stopSelecting() }
        }
      }
    }
    .photosPicker(isPresented: $picksPhotos, selection: $photos, preferredItemEncoding: .current)
    .fileImporter(
      isPresented: $picksFiles, allowedContentTypes: [.item, .folder], allowsMultipleSelection: true
    ) {
      if case .success(let files) = $0 { transfers.upload(files, into: target) }
    }
    .dropDestination(for: URL.self) { files, _ in
      guard model.allowsChanges else { return false }
      transfers.upload(files, into: target)
      return true
    }
    .alert("New Folder", isPresented: $createsFolder) {
      TextField("Name", text: $newName)
        .autocorrectionDisabled().textInputAutocapitalization(.never)
      Button("Create") { transfers.createFolder(newName, in: target) }
        .disabled(ObjectChanges.nameProblem(newName) != nil)
      Button("Cancel", role: .cancel) {}
    }
    .alert(
      "Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
      presenting: renaming
    ) { row in
      TextField("Name", text: $newName)
        .autocorrectionDisabled().textInputAutocapitalization(.never)
      Button("Rename") { if newName != row.name { transfers.rename(row, to: newName, in: target) } }
        .disabled(ObjectChanges.nameProblem(newName) != nil)
      Button("Cancel", role: .cancel) {}
    }
    .alert(
      deleting.count == 1 ? "Delete “\(deleting[0].name)”?" : "Delete \(countLabel(deleting.count, "item"))?",
      isPresented: Binding(get: { !deleting.isEmpty }, set: { if !$0 { deleting = [] } }),
      presenting: deleting
    ) { rows in
      Button("Delete", role: .destructive) {
        transfers.delete(rows, in: target)
        stopSelecting()
      }
      Button("Cancel", role: .cancel) {}
    } message: { _ in
      Text("If the bucket keeps versions, you can bring files back. Otherwise they’re gone for good.")
    }
    .alert(
      "Something went wrong", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })
    ) {
    } message: {
      Text(problem ?? "")
    }
  }

  private var subtitle: String {
    (target.location.parent?.prefix.isEmpty ?? true)
      ? target.location.bucket : "\(target.location.bucket) / \(target.location.parent?.displayName ?? "")"
  }

  // MARK: Cover

  private var cover: some View {
    let facts = library.facts(target.location.bucket, in: target.profileID)
    return VStack(alignment: .leading, spacing: 6) {
      Spacer()
      Text(target.location.bucket)
        .font(.largeTitle.bold())
        .lineLimit(2)
        .minimumScaleFactor(0.7)
      Text([facts?.line, facts?.price.map { "\($0) a month" }].compactMap { $0 }.joined(separator: " · "))
        .font(.subheadline.weight(.medium))
        .opacity(0.9)
        .opacity(facts == nil ? 0 : 1)
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 20)
    .padding(.bottom, 22)
    .frame(maxWidth: .infinity, alignment: .leading)
    .frame(height: 264)
    .background {
      BucketCover(target.location.bucket)
        // Pulling down stretches the cover instead of opening a gap above it.
        .visualEffect { content, proxy in
          let pull = max(0, proxy.frame(in: .scrollView).minY)
          return content.scaleEffect((proxy.size.height + pull) / proxy.size.height, anchor: .bottom)
        }
    }
  }

  // MARK: Content

  @ViewBuilder private func content(folders: [BrowserRow], files: [BrowserRow]) -> some View {
    if let failure = model.problem {
      ProblemView(failure: failure) { Task { await model.load() } }.padding(.horizontal)
    }
    if model.isLoadingFirstPage || (model.moment != nil && model.history?.isRunning == true && files.isEmpty)
    {
      ProgressView().controlSize(.large).padding(.top, 90)
    } else if folders.isEmpty, files.isEmpty, model.problem == nil {
      empty
    } else {
      LazyVStack(alignment: .leading, spacing: 24) {
        if !folders.isEmpty { folderTiles(folders) }
        let media = layout == .gallery ? files.filter(\.isVisual) : []
        let others = layout == .gallery ? files.filter { !$0.isVisual } : files
        if !media.isEmpty { gallery(media) }
        if !others.isEmpty { list(others) }
        if model.session.nextToken != nil, model.moment == nil {
          ProgressView()
            .frame(maxWidth: .infinity)
            .onAppear { model.session.loadNextPage() }
            // Appears once; asks again after each page while it is still in view.
            .id(model.session.objects.count + model.session.prefixes.count)
        }
      }
      .animation(.smooth(duration: 0.3), value: model.moment)
    }
  }

  private var empty: some View {
    ContentUnavailableView {
      Label {
        Text("Nothing here")
      } icon: {
        BucketMark(showsCards: false).frame(height: 76).foregroundStyle(tint)
      }
    } description: {
      Text(
        model.moment != nil
          ? "This folder was empty then."
          : model.allowsChanges ? "Upload the first file." : "This folder is empty.")
    } actions: {
      if model.allowsChanges { Button("Upload Photos") { picksPhotos = true }.buttonStyle(.glassProminent) }
    }
    .padding(.top, 60)
  }

  private func folderTiles(_ folders: [BrowserRow]) -> some View {
    let sizes = isRoot ? library.facts(target.location.bucket, in: target.profileID)?.folders ?? [:] : [:]
    return LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 10)], spacing: 10) {
      ForEach(folders) { row in
        let size = sizes[row.name]
        Group {
          if isSelecting {
            Button {
              toggle(row)
            } label: {
              FolderTile(name: row.name, bytes: size, tint: tint)
            }
          } else if let folder = model.folder(row.fullKey) {
            NavigationLink(value: folder) { FolderTile(name: row.name, bytes: size, tint: tint) }
              .contextMenu { menu(row) }
          }
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) { check(row).padding(8) }
        .accessibilityAddTraits(selection.contains(row.id) ? .isSelected : [])
      }
    }
    .padding(.horizontal)
  }

  private func gallery(_ files: [BrowserRow]) -> some View {
    LazyVGrid(columns: GalleryCell.columns, spacing: 2) {
      ForEach(files) { row in
        Button {
          tap(row)
        } label: {
          GalleryCell(row: row, source: model.source)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottomTrailing) { check(row, onPicture: true).padding(6) }
        .opacity(isSelecting && selection.contains(row.id) ? 0.75 : 1)
        .accessibilityAddTraits(selection.contains(row.id) ? .isSelected : [])
        .matchedTransitionSource(id: row.id, in: zoom)
        .contextMenu { menu(row) }
      }
    }
  }

  private func list(_ files: [BrowserRow]) -> some View {
    LazyVStack(spacing: 0) {
      ForEach(files) { row in
        Button {
          tap(row)
        } label: {
          HStack(spacing: 12) {
            if isSelecting { check(row) }
            FileRow(row: row, source: model.source)
          }
          .padding(.horizontal)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection.contains(row.id) ? .isSelected : [])
        .matchedTransitionSource(id: row.id, in: zoom)
        .contextMenu { menu(row) }
        if row.id != files.last?.id { Divider().padding(.leading, 74) }
      }
    }
  }

  @ViewBuilder private func check(_ row: BrowserRow, onPicture: Bool = false) -> some View {
    if isSelecting {
      let on = selection.contains(row.id)
      Image(systemName: on ? "checkmark.circle.fill" : "circle")
        .font(.title3)
        .foregroundStyle(
          on || onPicture ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary), Color.accentColor
        )
        .shadow(color: .black.opacity(onPicture ? 0.5 : 0), radius: 3)
        .contentTransition(.symbolEffect(.replace))
        .accessibilityHidden(true)
    }
  }

  // MARK: Actions

  private func tap(_ row: BrowserRow) {
    if isSelecting {
      toggle(row)
    } else {
      shownInPreview = row.id
      preview = PreviewStart(id: row.id)
    }
  }

  private func toggle(_ row: BrowserRow) {
    if selection.remove(row.id) == nil { selection.insert(row.id) }
  }

  private func stopSelecting() {
    withAnimation(.snappy) {
      isSelecting = false
      selection = []
    }
  }

  @ViewBuilder private func menu(_ row: BrowserRow) -> some View {
    if let object = row.object, let source = model.source {
      ShareLink(
        item: RemoteFile(object: object, versionID: row.versionID, source: source, app: library.app),
        preview: SharePreview(row.name)
      ) { Label("Share File…", systemImage: "square.and.arrow.up") }
      Button("Share as Link…", systemImage: "link") { panel = .link(row) }
      Button("Get Info", systemImage: "info.circle") { panel = .info(row) }
    } else if let folder = model.folder(row.fullKey) {
      pin(folder.location)
    }
    Button("Copy S3 Address", systemImage: "doc.on.doc") {
      UIPasteboard.general.string = "s3://\(target.location.bucket)/\(row.fullKey)"
    }
    if model.allowsChanges {
      Divider()
      Button("Rename…", systemImage: "pencil") {
        newName = row.name
        renaming = row
      }
      Button("Move…", systemImage: "folder") { panel = .move([row]) }
      Button("Delete…", systemImage: "trash", role: .destructive) { deleting = [row] }
    }
  }

  @ViewBuilder private func pin(_ location: S3Location) -> some View {
    let isPinned = model.profile?.favorites.contains(location) == true
    Button(isPinned ? "Unpin" : "Pin to Buckets", systemImage: isPinned ? "pin.slash" : "pin") {
      Task {
        do { try await library.app.toggleFavorite(location, in: target.profileID) } catch {
          problem = AppModel.failure(for: error).message
        }
      }
    }
  }

  /// The way up, from this folder to the bucket.
  @ViewBuilder private var ancestors: some View {
    let chain = Array(sequence(first: target.location) { $0.parent }.dropFirst())
    ForEach(chain, id: \.self) { location in
      NavigationLink(value: InsightTarget(profileID: target.profileID, location: location)) {
        Label(location.displayName, systemImage: location.prefix.isEmpty ? "shippingbox" : "folder")
      }
    }
  }

  // MARK: Toolbar

  @ToolbarContentBuilder private func toolbar(all: [BrowserRow], chosen: [BrowserRow]) -> some ToolbarContent
  {
    if isSelecting {
      ToolbarItem(placement: .topBarLeading) {
        Button(chosen.count == all.count ? "Select None" : "Select All") {
          selection = chosen.count == all.count ? [] : Set(all.map(\.id))
        }
      }
      ToolbarItem(placement: .confirmationAction) {
        Button("Done", systemImage: "checkmark") { stopSelecting() }
      }
      ToolbarItem(placement: .bottomBar) {
        if let source = model.source {
          let files = chosen.compactMap(\.object)
          ShareLink(
            items: files.map { RemoteFile(object: $0, versionID: nil, source: source, app: library.app) }
          ) {
            SharePreview(ObjectChanges.name(of: $0.object.key))
          }
          .disabled(files.isEmpty || files.count != chosen.count)
        }
      }
      ToolbarSpacer(.flexible, placement: .bottomBar)
      ToolbarItem(placement: .bottomBar) {
        Text(chosen.isEmpty ? "Select items" : "\(chosen.count) selected")
          .font(.subheadline.weight(.medium)).fixedSize()
      }
      .sharedBackgroundVisibility(.hidden)
      ToolbarSpacer(.flexible, placement: .bottomBar)
      if model.allowsChanges {
        ToolbarItemGroup(placement: .bottomBar) {
          Button("Move", systemImage: "folder") { panel = .move(chosen) }.disabled(chosen.isEmpty)
          Button("Delete", systemImage: "trash", role: .destructive) { deleting = chosen }
            .disabled(chosen.isEmpty)
        }
      }
    } else {
      if model.allowsChanges {
        ToolbarItem(placement: .topBarTrailing) {
          Menu("Add", systemImage: "plus") {
            Button("Photos & Videos", systemImage: "photo.on.rectangle") { picksPhotos = true }
            Button("Files", systemImage: "doc") { picksFiles = true }
            Divider()
            Button("New Folder", systemImage: "folder.badge.plus") {
              newName = ""
              createsFolder = true
            }
          }
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
      }
      ToolbarItem(placement: .topBarTrailing) {
        Menu("More", systemImage: "ellipsis") {
          Button("Select", systemImage: "checkmark.circle") { withAnimation(.snappy) { isSelecting = true } }
            .disabled(all.isEmpty || model.moment != nil)
          pin(target.location)
          Button("Go Back in Time", systemImage: "clock.arrow.circlepath") {
            withAnimation(.snappy) { model.startTimeTravel() }
          }
          .disabled(model.source == nil || model.moment != nil)
          Divider()
          Picker("View", selection: $layout) {
            Label("Gallery", systemImage: "square.grid.3x3").tag(Layout.gallery)
            Label("List", systemImage: "list.bullet").tag(Layout.list)
          }
          Picker("Sort By", selection: $sort) {
            ForEach(FolderSort.allCases, id: \.self) { Text($0.title).tag($0) }
          }
          .pickerStyle(.menu)
        }
      }
    }
  }
}

extension BrowserRow {
  /// Shown as a picture rather than as a name.
  var isVisual: Bool { symbol == "photo" || isVideo }
}

private struct FolderTile: View {
  let name: String
  let bytes: Int64?
  let tint: Color

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "folder.fill").font(.title2).foregroundStyle(tint.gradient)
      VStack(alignment: .leading, spacing: 1) {
        Text(name).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
        if let bytes {
          Text(bytes.formatted(.byteCount(style: .file)))
            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 14)
    .frame(minHeight: 62)
    .background(.fill.tertiary, in: .rect(cornerRadius: 18, style: .continuous))
    .contentShape(.rect(cornerRadius: 18, style: .continuous))
  }
}

/// One square of a wall of pictures.
struct GalleryCell: View {
  static let columns = [GridItem(.adaptive(minimum: 116), spacing: 2)]
  let row: BrowserRow
  let source: AppModel.DownloadSource?

  var body: some View {
    Color.clear
      .aspectRatio(1, contentMode: .fit)
      .overlay { Thumbnail(row: row, source: source) }
      .overlay(alignment: .bottomLeading) {
        if row.isVideo {
          Image(systemName: "play.fill").font(.footnote).foregroundStyle(.white).shadow(radius: 3).padding(8)
        }
      }
      .clipped()
      .contentShape(.rect)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(row.accessibilityLabel)
  }
}

struct FileRow: View {
  let row: BrowserRow
  let source: AppModel.DownloadSource?
  /// Shown instead of the date, such as the folder of a search result.
  var detail: String?

  var body: some View {
    HStack(spacing: 14) {
      Thumbnail(row: row, source: source, symbolSize: 19)
        .frame(width: 44, height: 44)
        .clipShape(.rect(cornerRadius: 11, style: .continuous))
      VStack(alignment: .leading, spacing: 3) {
        Text(row.name).lineLimit(1).truncationMode(.middle)
        Text(
          [row.sizeLabel, detail ?? row.object?.lastModified?.formatted(date: .abbreviated, time: .omitted)]
            .compactMap { $0 }.joined(separator: " · ")
        )
        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 9)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(row.accessibilityLabel)
  }
}

/// Slides the folder through every moment it changed.
private struct TimeScrubber: View {
  let model: FolderModel
  @State private var position = 1.0

  var body: some View {
    let moments = model.moments
    VStack(spacing: 12) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(position == 1 ? "Now" : model.moment?.formatted(.dateTime.day().month(.wide).year()) ?? "")
            .font(.headline)
            .contentTransition(.numericText())
          Text(model.moment?.formatted(date: .omitted, time: .shortened) ?? "")
            .font(.subheadline).foregroundStyle(.secondary)
            .contentTransition(.numericText())
        }
        .monospacedDigit()
        Spacer()
        Button("Done", systemImage: "xmark") { withAnimation(.snappy) { model.endTimeTravel() } }
          .labelStyle(.iconOnly)
          .buttonStyle(.glass)
          .buttonBorderShape(.circle)
      }
      if model.history?.isRunning == true {
        HStack(spacing: 10) {
          ProgressView()
          Text("Reading earlier versions…").foregroundStyle(.secondary)
        }
        .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).frame(height: 32)
      } else if moments.count > 1 {
        Slider(value: $position, in: 0...1) {
          Text("Moment")
        } minimumValueLabel: {
          Text(moments[0], format: .dateTime.day().month(.abbreviated))
        } maximumValueLabel: {
          Text("Now")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
      } else {
        Text("This bucket keeps no earlier versions here.")
          .font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .padding(18)
    .glassEffect(.regular, in: .rect(cornerRadius: 30, style: .continuous))
    .padding(.horizontal)
    .padding(.bottom, 6)
    .onChange(of: position) { _, position in
      // Steps from change to change, so every tick shows something different.
      let index = Int((position * Double(moments.count - 1)).rounded())
      let moment = position >= 1 ? Date.now : moments[index]
      if model.moment != moment { withAnimation(.snappy(duration: 0.2)) { model.moment = moment } }
    }
    .sensoryFeedback(.selection, trigger: model.moment)
  }
}
