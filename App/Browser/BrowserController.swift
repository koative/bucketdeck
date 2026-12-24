import AppKit
import BucketdeckCore
import Observation
import SwiftUI

enum BrowserLayout: String {
  case grid
  case list
}

/// Previous-versions views of the current folder, built from `FolderHistory`.
enum HistoryMode: Equatable {
  /// Current files plus files whose latest entry is a delete marker.
  case deleted
  /// The folder's files as they were at the date.
  case asOf(Date)
}

/// Window-level browser UI state shared by the views and the menu commands.
@MainActor @Observable
final class BrowserController {
  let model: AppModel

  var layout: BrowserLayout =
    BrowserLayout(rawValue: UserDefaults.standard.string(forKey: "browserLayout") ?? "") ?? .grid
  {
    didSet { UserDefaults.standard.set(layout.rawValue, forKey: "browserLayout") }
  }
  var sortOrder: [KeyPathComparator<BrowserRow>] = [
    KeyPathComparator(\BrowserRow.name, comparator: .localizedStandard)
  ]
  var selection = Set<BrowserRow.ID>()
  var showsInspector = false
  var editorTarget: EditorTarget?
  var showsLocationSheet = false
  /// The ⌘K palette over the browser window.
  var showsPalette = false
  var showsNewBucket = false
  var showsAsOfSheet = false
  var shareTarget: ShareTarget?
  /// Message of the last failed favorites change, shown in an alert.
  var favoriteError: String?
  private(set) var history = LocationHistory()
  /// Filters the loaded rows; also the query of `deepSearch`. Clearing it returns to the folder.
  var searchText = "" {
    didSet { if searchText.isEmpty { endSearch() } }
  }
  /// Bumped by Edit ▸ Find (⌘F); the browser focuses its search field on change.
  private(set) var searchFocusRequest = 0
  /// Mirrors the search field's focus so ⌘↑/⌘↓ menu items step aside for text editing.
  var isSearchFocused = false

  func focusSearch() { searchFocusRequest += 1 }
  /// Search below the current folder; while set, its results replace the folder's rows.
  private(set) var deepSearch: DeepSearch?
  /// Kept across navigation; each folder loads its own `folderHistory`. Deep search lists current objects
  /// only, so it ends when a history mode starts.
  var historyMode: HistoryMode? {
    didSet {
      guard historyMode != oldValue else { return }
      if historyMode != nil { endSearch() }
      loadHistory()
    }
  }
  private(set) var folderHistory: FolderHistory?
  /// Why the last history mode was switched off.
  private(set) var historyFailure: S3Failure?
  /// Item selected by a link or search result once its folder has loaded; the view scrolls to it.
  private(set) var revealedID: BrowserRow.ID?
  /// Quick Look file. Replacing or clearing it (Quick Look closed) removes the old private temp directory.
  var previewURL: URL? {
    didSet {
      if let oldValue, oldValue != previewURL {
        try? FileManager.default.removeItem(at: oldValue.deletingLastPathComponent())
      }
    }
  }
  private(set) var preparingPreview: ObjectSummary?
  private(set) var previewFailure: PreviewFailure?
  let transfers = TransferList()
  /// Bumped after every finished write, so views reload details and versions.
  private(set) var changeGeneration = 0
  /// New Folder sheet while set.
  var newFolderParent: S3Location?
  var renameTarget: RenameTarget?
  var moveTarget: MoveTarget?
  #if PRO
    var copyAcrossTarget: CopyAcrossTarget?
  #endif
  var deleteConfirmation: DeleteConfirmation?
  var metadataTarget: MetadataTarget?

  #if PRO
    @ObservationIgnored var pro: ProStore?
  #endif

  @ObservationIgnored private var anchor: BrowserRow.ID?
  @ObservationIgnored private var selectionAfterLoad: BrowserRow.ID?
  @ObservationIgnored private var pendingReveal: BrowserRow.ID?
  @ObservationIgnored private var deepSearchQuery: String?
  /// The browser window; save and open panels attach to it.
  @ObservationIgnored weak var window: NSWindow?
  @ObservationIgnored private var previewTask: Task<Void, Never>?

  init(model: AppModel) {
    self.model = model
    // Quitting doesn't close the Quick Look panel, so its temporary copy would outlive the app.
    NotificationCenter.default.addObserver(
      forName: NSApplication.willTerminateNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.previewURL = nil }
    }
  }

  var isSheetPresented: Bool {
    #if PRO
      if copyAcrossTarget != nil || pro?.offer != nil { return true }
    #endif
    return editorTarget != nil || showsLocationSheet || showsPalette || showsNewBucket || showsAsOfSheet
      || shareTarget != nil
      || newFolderParent != nil
      || renameTarget != nil || moveTarget != nil
      || metadataTarget != nil || transfers.conflict != nil
      || deleteConfirmation != nil
  }

  // MARK: Rows and sorting

  /// Search results, or the folder's (or its history's) folders then files, filtered by `searchText`;
  /// each group in `sortOrder`.
  func rows() -> [BrowserRow] {
    let order = sortOrder + [KeyPathComparator(\BrowserRow.name, comparator: .localizedStandard)]
    let rows = Self.filter(unsortedRows(), by: deepSearch == nil ? searchText : "")
    return rows.filter(\.isFolder).sorted(using: order) + rows.filter { !$0.isFolder }.sorted(using: order)
  }

  /// Case- and diacritic-insensitive substring match on the name; a blank filter keeps every row.
  nonisolated static func filter(_ rows: [BrowserRow], by text: String) -> [BrowserRow] {
    let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    return query.isEmpty ? rows : rows.filter { $0.name.localizedStandardContains(query) }
  }

  /// Every row of the current view, unfiltered; the source for lookups by ID.
  // shortcut: rebuilt per call (history modes re-run VersionTimeline, O(versions)); cache per
  // history/listing change if folders with ~100k versions feel slow.
  private func unsortedRows() -> [BrowserRow] {
    if let deepSearch {
      return deepSearch.results.map { BrowserRow(object: $0, parentPrefix: BrowserRow.folder(of: $0.key)) }
    }
    guard let location = model.browser.location else { return [] }
    var prefixes = model.browser.prefixes
    var files: [BrowserRow]
    if let historyMode, let folderHistory, folderHistory.location == location {
      // shortcut: folders aren't time-filtered (any that ever held a version shows); recurse if needed.
      let listed = Set(prefixes.map { Array($0.utf8) })
      prefixes += folderHistory.prefixes.filter { !listed.contains(Array($0.utf8)) }
      files = Self.versionRows(
        historyMode, versions: folderHistory.versions, current: model.browser.objects,
        parentPrefix: location.prefix)
    } else {
      files = model.browser.objects.map { BrowserRow(object: $0, parentPrefix: location.prefix) }
    }
    // A folder's own zero-byte marker ("photos/") is how S3 keeps an empty folder, not a file inside it.
    let marker = Array(location.prefix.utf8)
    files.removeAll { $0.object?.size == 0 && $0.id.key == marker }
    return prefixes.map { BrowserRow(prefix: $0, parentPrefix: location.prefix) } + files
  }

  /// File rows for `mode`: `.deleted` adds each deleted key's newest real version to the listed files;
  /// `.asOf` is the snapshot at the date, with keys deleted since marked `isDeleted`.
  nonisolated static func versionRows(
    _ mode: HistoryMode, versions: [ObjectVersion], current: [ObjectSummary], parentPrefix: String
  ) -> [BrowserRow] {
    let deleted = VersionTimeline.deleted(versions)
    switch mode {
    case .deleted:
      let listed = Set(current.map(\.id))
      return current.map { BrowserRow(object: $0, parentPrefix: parentPrefix) }
        + deleted.filter { !listed.contains(Array($0.key.utf8)) }.map {
          BrowserRow(object: $0.summary, parentPrefix: parentPrefix, versionID: $0.versionID, isDeleted: true)
        }
    case .asOf(let date):
      // Always the listed version: "latest" was true when the history loaded, not necessarily now.
      let deletedKeys = Set(deleted.map { Array($0.key.utf8) })
      return VersionTimeline.snapshot(versions, at: date).map {
        BrowserRow(
          object: $0.summary, parentPrefix: parentPrefix, versionID: $0.versionID,
          isDeleted: deletedKeys.contains(Array($0.key.utf8)))
      }
    }
  }

  var sortKey: PartialKeyPath<BrowserRow> {
    get {
      guard let keyPath = sortOrder.first?.keyPath else { return \BrowserRow.name }
      return keyPath
    }
    set {
      let order = sortOrder.first?.order ?? .forward
      let comparator: KeyPathComparator<BrowserRow>
      if newValue == \BrowserRow.sortSize {
        comparator = KeyPathComparator(\BrowserRow.sortSize, order: order)
      } else if newValue == \BrowserRow.sortModified {
        comparator = KeyPathComparator(\BrowserRow.sortModified, order: order)
      } else {
        comparator = KeyPathComparator(\BrowserRow.name, comparator: .localizedStandard, order: order)
      }
      sortOrder = [comparator]
    }
  }

  var sortsAscending: Bool {
    get { sortOrder.first?.order != .reverse }
    set {
      guard !sortOrder.isEmpty else { return }
      sortOrder[0].order = newValue ? .forward : .reverse
    }
  }

  // MARK: Selection

  /// Grid click: plain click selects, ⌘ toggles, ⇧ adds the range from the anchor.
  nonisolated static func clicking(
    _ id: BrowserRow.ID, in ids: [BrowserRow.ID], selection: Set<BrowserRow.ID>, anchor: BrowserRow.ID?,
    extend: Bool, toggle: Bool
  ) -> (selection: Set<BrowserRow.ID>, anchor: BrowserRow.ID?) {
    if extend, let anchor, let from = ids.firstIndex(of: anchor), let to = ids.firstIndex(of: id) {
      return (selection.union(ids[min(from, to)...max(from, to)]), anchor)
    }
    if toggle { return (selection.symmetricDifference([id]), id) }
    return ([id], id)
  }

  func click(_ id: BrowserRow.ID, in ids: [BrowserRow.ID], extend: Bool, toggle: Bool) {
    (selection, anchor) = Self.clicking(
      id, in: ids, selection: selection, anchor: anchor, extend: extend, toggle: toggle)
  }

  /// Arrow-key movement in the grid; returns the newly selected item so the view can scroll to it.
  func moveSelection(by offset: Int, in ids: [BrowserRow.ID]) -> BrowserRow.ID? {
    guard !ids.isEmpty else { return nil }
    let current = anchor.flatMap { ids.firstIndex(of: $0) } ?? ids.firstIndex { selection.contains($0) }
    let target = ids[current.map { min(max($0 + offset, 0), ids.count - 1) } ?? 0]
    selection = [target]
    anchor = target
    return target
  }

  func selectAll(_ ids: [BrowserRow.ID]) {
    selection = Set(ids)
  }

  /// Context-menu target: the whole selection when the clicked item is part of it.
  func targets(for id: BrowserRow.ID) -> Set<BrowserRow.ID> {
    selection.contains(id) ? selection : [id]
  }

  func objects(for ids: Set<BrowserRow.ID>) -> [ObjectSummary] {
    fileRows(for: ids).compactMap(\.object)
  }

  /// File rows among `ids`, with their `versionID`s.
  func fileRows(for ids: Set<BrowserRow.ID>) -> [BrowserRow] {
    unsortedRows().filter { !$0.isFolder && ids.contains($0.id) }
  }

  /// Listed rows among `ids`, folders included.
  func listedRows(for ids: Set<BrowserRow.ID>) -> [BrowserRow] {
    unsortedRows().filter { ids.contains($0.id) }
  }

  /// The folder `id` names in the current bucket; nil for files.
  func location(of id: BrowserRow.ID) -> S3Location? {
    guard id.isFolder, let bucket = model.browser.location?.bucket else { return nil }
    return try? S3Location(bucket: bucket, prefix: id.keyString)
  }

  /// Target of folder-wide commands: the one selected folder, else the current folder.
  var folderTarget: S3Location? {
    (selection.count == 1 ? selection.first.flatMap(location(of:)) : nil) ?? model.browser.location
  }

  func showInfo(_ ids: Set<BrowserRow.ID>) {
    selection = ids
    showsInspector = true
  }

  // MARK: Navigation

  /// Folder → navigate; search result → reveal in its folder; file → Quick Look, or reveal in the
  /// inspector when too large to preview.
  func open(_ id: BrowserRow.ID) {
    if let location = location(of: id) {
      model.open(location)
    } else if deepSearch != nil {
      reveal(id)
    } else if let row = fileRows(for: [id]).first, let object = row.object {
      quickLook(object, versionID: row.versionID)
    }
  }

  func openSelection() {
    if selection.count == 1, let id = selection.first { open(id) }
  }

  func goBack() {
    if let location = history.back() { model.open(location) }
  }

  func goForward() {
    if let location = history.forward() { model.open(location) }
  }

  var enclosingLocation: S3Location? {
    guard let location = model.browser.location, !location.prefix.isEmpty else { return nil }
    // Bytes, not Characters: a "/" fused with a combining mark is still a separator in S3.
    var bytes = Array(location.prefix.utf8)
    if bytes.last == UInt8(ascii: "/") { bytes.removeLast() }
    let parent = bytes.lastIndex(of: UInt8(ascii: "/")).map { bytes[...$0] } ?? []
    return try? S3Location(bucket: location.bucket, prefix: String(decoding: parent, as: UTF8.self))
  }

  func goToEnclosingFolder() {
    guard let current = model.browser.location, let parent = enclosingLocation else { return }
    selectionAfterLoad = BrowserRow.ID(isFolder: true, key: Array(current.prefix.utf8))
    model.open(parent)
  }

  /// Called by the view whenever `model.browser.location` changes.
  func locationChanged(to location: S3Location?) {
    history.visit(location)
    let restored = location == nil ? nil : selectionAfterLoad
    selection = restored.map { [$0] } ?? []
    anchor = restored
    selectionAfterLoad = nil
    cancelPreview()
    previewURL = nil
    previewFailure = nil
    searchText = ""
    revealedID = nil
    // Their items, folders and links belong to the location (and connection) being left.
    newFolderParent = nil
    renameTarget = nil
    moveTarget = nil
    #if PRO
      copyAcrossTarget = nil
    #endif
    deleteConfirmation = nil
    metadataTarget = nil
    shareTarget = nil
    loadHistory()
  }

  /// Called by the view when a listing finishes, and when folder versions finish loading: selects the item
  /// a link or search result asked for.
  func revealPendingSelection() {
    // While connecting, a finishing listing belongs to the folder being left.
    guard !model.isConnecting, model.browser.location != nil else { return }
    if let key = model.consumePendingSelectionKey() {
      pendingReveal = BrowserRow.ID(isFolder: false, key: Array(key.utf8))
    }
    guard let pending = pendingReveal else { return }
    // shortcut: only finds items on loaded pages; page on until found if deep links into huge folders matter.
    guard let id = Self.revealTarget(pending, in: unsortedRows().map(\.id)) else {
      // History rows appear only once the folder's versions have loaded.
      if historyMode == nil || folderHistory?.isRunning != true { pendingReveal = nil }
      return
    }
    pendingReveal = nil
    if id != pending, let folder = location(of: id) {
      model.open(folder)
      return
    }
    selection = [id]
    anchor = id
    revealedID = id
    showsInspector = true
  }

  /// `id` when listed, else the folder a link without a trailing slash meant (`photos` → `photos/`).
  nonisolated static func revealTarget(_ id: BrowserRow.ID, in ids: [BrowserRow.ID]) -> BrowserRow.ID? {
    if ids.contains(id) { return id }
    let folder = BrowserRow.ID(isFolder: true, key: id.key + [UInt8(ascii: "/")])
    return !id.isFolder && ids.contains(folder) ? folder : nil
  }

  /// Leaves the search and selects the result in its folder.
  private func reveal(_ id: BrowserRow.ID) {
    guard let bucket = model.browser.location?.bucket,
      let folder = try? S3Location(bucket: bucket, prefix: BrowserRow.folder(of: id.keyString))
    else { return }
    searchText = ""
    pendingReveal = id
    if folder == model.browser.location {
      revealPendingSelection()
    } else {
      model.open(folder)
    }
  }

  // MARK: Search

  /// Searches everything below the current folder for `searchText`. Not in history modes: the search
  /// lists current objects, so typing only filters the history rows there.
  func searchAll() {
    let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty, historyMode == nil, let location = model.browser.location else { return }
    // Return and the pause-triggered search ask for the same search; keep the running or finished one.
    if let deepSearch, deepSearch.location == location, deepSearchQuery == query, deepSearch.failure == nil {
      return
    }
    guard let source = model.downloadSource() else { return }
    deepSearch?.cancel()
    let search = DeepSearch(repository: model.repository, source: source, location: location)
    deepSearch = search
    deepSearchQuery = query
    search.run(query: query)
  }

  private func endSearch() {
    deepSearch?.cancel()
    deepSearch = nil
  }

  // MARK: Previous versions

  /// ⌘R, the toolbar and Try Again: reloads the listing and, in a history mode, the folder's versions.
  func refresh() {
    model.refresh()
    folderHistory?.cancel()
    folderHistory = nil
    loadHistory()
  }

  /// Exit button and failures: leaves Browse As Of / Show Deleted Files.
  func exitHistory() {
    historyMode = nil
  }

  func dismissHistoryFailure() {
    historyFailure = nil
  }

  /// Loads the current folder's versions when a history mode is on and they aren't loaded yet.
  private func loadHistory() {
    historyFailure = nil
    guard historyMode != nil, let location = model.browser.location else {
      folderHistory?.cancel()
      folderHistory = nil
      return
    }
    guard folderHistory?.location != location, let source = model.downloadSource() else { return }
    folderHistory?.cancel()
    let folderHistory = FolderHistory(repository: model.repository, source: source, location: location)
    self.folderHistory = folderHistory
    folderHistory.start()
    Task {
      await folderHistory.task?.value
      guard self.folderHistory === folderHistory else { return }
      // E.g. a provider without versioning support: say why and switch the mode off.
      if let failure = folderHistory.failure {
        historyMode = nil
        historyFailure = failure
      }
      revealPendingSelection()
    }
  }

  /// Drops selected items that vanished after a refresh or reload of the same folder.
  func pruneSelection(to ids: [BrowserRow.ID]) {
    guard !selection.isEmpty else { return }
    selection.formIntersection(ids)
  }

  /// Reloads what a write changed and selects `id` when given (an item of the shown folder).
  func finishWrite(selecting id: BrowserRow.ID? = nil) {
    changeGeneration += 1
    refresh()
    if let id {
      selection = [id]
      anchor = id
    }
  }

  // MARK: Quick Look

  /// The one selected file.
  var quickLookTarget: BrowserRow? {
    guard selection.count == 1, let id = selection.first, !id.isFolder else { return nil }
    return fileRows(for: [id]).first
  }

  func toggleQuickLook() {
    if previewURL != nil {
      previewURL = nil
    } else if let row = quickLookTarget, let object = row.object {
      quickLook(object, versionID: row.versionID)
    }
  }

  /// `versionID` nil previews the current version.
  func quickLook(_ object: ObjectSummary, versionID: String? = nil) {
    let id = BrowserRow.ID(isFolder: false, key: object.id)
    guard object.size <= BrowserRow.previewLimit else {
      selection = [id]
      anchor = id
      showsInspector = true
      return
    }
    guard let source = model.downloadSource() else { return }
    cancelPreview()
    previewFailure = nil
    preparingPreview = object
    previewTask = Task {
      do {
        let url = try await model.downloadToPrivateTemp(
          object, versionID: versionID, from: source, maximumBytes: BrowserRow.previewLimit)
        guard !Task.isCancelled else {
          try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
          return
        }
        previewURL = url
      } catch {
        guard !Task.isCancelled else { return }
        previewFailure = PreviewFailure(id: id, message: AppModel.failure(for: error).message)
      }
      preparingPreview = nil
      previewTask = nil
    }
  }

  func cancelPreview() {
    previewTask?.cancel()
    previewTask = nil
    preparingPreview = nil
  }

  func dismissPreviewFailure() {
    previewFailure = nil
  }

  // MARK: Share and favorites

  /// Opens the share sheet for the file row `id`, at its version.
  func share(_ id: BrowserRow.ID) {
    guard let row = fileRows(for: [id]).first, let object = row.object else { return }
    shareTarget = ShareTarget(object: object, versionID: row.versionID)
  }

  func toggleFavorite(_ location: S3Location) {
    Task {
      do {
        try await model.toggleFavorite(location)
      } catch {
        favoriteError = AppModel.failure(for: error).message
      }
    }
  }

  // MARK: Pasteboard

  func copyURIs(_ ids: Set<BrowserRow.ID>) {
    guard let bucket = model.browser.location?.bucket else { return }
    copy(ids.map { "s3://\(bucket)/\($0.keyString)" }.sorted())
  }

  func copyKeys(_ ids: Set<BrowserRow.ID>) {
    copy(ids.map(\.keyString).sorted())
  }

  func copy(_ lines: [String]) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
  }
}
