import AppKit
import BucketdeckCore
import SwiftUI

struct ObjectBrowserView: View {
  let model: AppModel
  @Bindable var browser: BrowserController
  @FocusState private var isSearchFocused: Bool
  @State private var quickLook = QuickLookPanel()
  /// A Finder drag is over the content area (and not over a folder that takes it instead). The app's own
  /// items dropped here stay where they are, so they don't highlight it.
  @State private var isDropTargeted = false

  var body: some View {
    // Built once per render and shared by the grid, the list and the inspector.
    let rows = browser.rows()
    VStack(spacing: 0) {
      if let location = model.browser.location {
        // Search results and the filter bar show their own counts; a failed listing has nothing to count.
        let counts =
          !rows.isEmpty && browser.deepSearch == nil && !isFiltering && model.connectionFailure == nil
          && model.browser.failure == nil
        BucketHeader(location: location, count: counts ? countSummary(rows) : nil, browser: browser)
        HistoryBanner(browser: browser, deletedCount: isFiltering ? nil : rows.count(where: { $0.isDeleted }))
      }
      // Every state fills the space below the header, so the header stays at the top.
      content(rows)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dropDestination(for: BrowserDrop.self, isEnabled: browser.canModify) { drops, _ in
          if let location = model.browser.location { browser.accept(drops, into: location) }
        }
        .dropConfiguration { BrowserController.dropConfiguration($0) }
        .onDropSessionUpdated {
          isDropTargeted = browser.canModify && $0.phase.isOver && $0.localSession == nil
        }
        .overlay {
          if isDropTargeted {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
              .strokeBorder(Color.accentColor, lineWidth: 3)
              .padding(4)
              .allowsHitTesting(false)
          }
        }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) { ActionBar(rows: rows, browser: browser) }
    .inspector(isPresented: $browser.showsInspector) {
      InspectorPane(rows: rows, browser: browser)
        .inspectorColumnWidth(min: 260, ideal: 320, max: 440)
    }
    .onChange(of: browser.previewURL) { _, url in
      if let url {
        quickLook.show(url) { [browser] in if browser.previewURL == url { browser.previewURL = nil } }
      } else {
        quickLook.close()
      }
    }
    .modifier(FolderSearch(browser: browser, focus: $isSearchFocused))
    .onChange(of: browser.searchFocusRequest) { isSearchFocused = true }
    .onChange(of: isSearchFocused) { browser.isSearchFocused = isSearchFocused }
    .onSubmit(of: .search) { browser.searchAll() }
    .task(id: browser.searchText) {
      // Filtering only sees loaded pages, so a folder with more pages searches all of it after a pause.
      // History modes only filter their rows: the search lists current objects.
      guard browser.historyMode == nil, browser.deepSearch != nil || model.browser.nextToken != nil else {
        return
      }
      try? await Task.sleep(for: .milliseconds(400))
      guard !Task.isCancelled else { return }
      browser.searchAll()
    }
    .onChange(of: ListingState(location: model.browser.location, isLoading: model.browser.isLoading)) {
      old, new in
      if old.location != new.location { browser.locationChanged(to: new.location) }
      if !new.isLoading { browser.revealPendingSelection() }
    }
    .onChange(of: rows.map(\.id)) { _, ids in browser.pruneSelection(to: ids) }
    // A finished transfer's result belongs to the connection it ran in.
    .onChange(of: model.selectedProfileID) { browser.transfers.clearFinished() }
  }

  private var isFiltering: Bool {
    !browser.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  private struct ListingState: Equatable {
    let location: S3Location?
    let isLoading: Bool
  }

  @ViewBuilder
  private func content(_ rows: [BrowserRow]) -> some View {
    let failure = model.connectionFailure ?? model.browser.failure
    if let failure, rows.isEmpty {
      failureView(failure)
    } else if model.browser.location == nil && (model.isConnecting || model.browser.isLoading) {
      ProgressView("Connecting…")
    } else if model.profiles.isEmpty {
      WelcomeView(browser: browser)
    } else if let profile = model.selectedProfile, model.browser.location == nil, !model.buckets.isEmpty {
      ConnectionHomeView(profile: profile, browser: browser)
    } else if model.browser.location == nil {
      ContentUnavailableView {
        Label {
          Text("No buckets yet")
        } icon: {
          BucketArt(cards: BucketArt.deck, width: 130)
        }
      } description: {
        Text("If your key can’t list buckets, enter the bucket’s name in the connection’s settings.")
      } actions: {
        if model.selectedProfile?.allowsChanges == true {
          Button("New Bucket…") { browser.showsNewBucket = true }
            .buttonStyle(.glassProminent)
        }
        Button("Edit Connection…") { browser.editorTarget = EditorTarget(profile: model.selectedProfile) }
      }
    } else if let search = browser.deepSearch {
      PreviewStatus(browser: browser)
      SearchResultsView(rows: rows, search: search, browser: browser)
    } else {
      if let failure {
        StatusBanner(message: failure.message, isWarning: true, actionTitle: "Try Again") {
          model.browser.nextToken == nil ? browser.refresh() : model.loadNextPage()
        }
      }
      PreviewStatus(browser: browser)
      FilterBar(rowCount: rows.count, browser: browser)
      if rows.isEmpty && !browser.searchText.isEmpty {
        ContentUnavailableView.search(text: browser.searchText)
      } else if rows.isEmpty && browser.folderHistory?.isRunning == true {
        ProgressView("Loading previous versions…")
      } else if rows.isEmpty && model.browser.nextToken != nil {
        // S3 can return long runs of empty pages (e.g. delete markers); let the user keep going.
        ContentUnavailableView {
          Label("Nothing listed yet", systemImage: "folder")
        } description: {
          Text("S3 returned only empty pages so far. More results may follow.")
        } actions: {
          Button("Continue Listing") { model.loadNextPage() }
            .buttonStyle(.glassProminent)
            .disabled(model.browser.isLoading)
        }
      } else if rows.isEmpty {
        ContentUnavailableView {
          Label {
            Text("This folder is empty")
          } icon: {
            BucketArt(hue: BucketHue(model.browser.location?.bucket ?? ""), width: 110)
          }
        } description: {
          if browser.canModify { Text("Drop files here, or choose them.") }
        } actions: {
          if browser.canModify {
            Button("Upload Files…") { browser.uploadFiles() }
              .buttonStyle(.glassProminent)
          }
        }
      } else if browser.layout == .grid {
        BrowserGrid(rows: rows, browser: browser)
      } else {
        ObjectTableView(rows: rows, browser: browser)
      }
    }
  }

  /// "3 folders · 12 files". `rows` already leaves out the folder's own marker.
  private func countSummary(_ rows: [BrowserRow]) -> String {
    let folders = rows.count(where: { $0.isFolder })
    var parts = folders > 0 ? [countLabel(folders, "folder")] : []
    if folders == 0 || rows.count > folders { parts.append(countLabel(rows.count - folders, "file")) }
    if model.browser.nextToken != nil { parts.append("more available") }
    return parts.joined(separator: " · ")
  }

  private func failureView(_ failure: S3Failure) -> some View {
    ContentUnavailableView {
      Label(Self.title(for: failure.category), systemImage: "exclamationmark.triangle")
    } description: {
      VStack(spacing: 8) {
        Text(failure.message)
        if let detail = failure.technicalDetail {
          Text(detail)
            .font(.caption.monospaced())
            .textSelection(.enabled)
        }
      }
    } actions: {
      HStack {
        Button("Try Again") { browser.refresh() }
          .buttonStyle(.glassProminent)
        if Self.editableCategories.contains(failure.category), let profile = model.selectedProfile {
          Button("Edit Connection…") { browser.editorTarget = EditorTarget(profile: profile) }
        }
        if browser.enclosingLocation != nil {
          Button("Go to Enclosing Folder") { browser.goToEnclosingFolder() }
        }
      }
    }
  }

  private static let editableCategories: [S3Failure.Category] = [
    .authentication, .authorization, .missingCredentials, .regionOrEndpoint, .network, .tls, .timeout,
    .notFound,
  ]

  private static func title(for category: S3Failure.Category) -> String {
    switch category {
    case .authentication: "Credentials rejected"
    case .authorization: "Access denied"
    case .network, .tls, .timeout: "Can’t reach the endpoint"
    case .notFound: "Not found"
    case .service: "Service unavailable"
    case .missingCredentials: "Credentials missing"
    case .regionOrEndpoint: "Check bucket and endpoint"
    default: "Something went wrong"
    }
  }
}

/// Context menu for grid cards, table rows and search results; `ids` is the clicked item or the selection
/// containing it.
struct BrowserItemMenu: View {
  let ids: Set<BrowserRow.ID>
  let browser: BrowserController

  var body: some View {
    let files = browser.fileRows(for: ids)
    let folder = ids.count == 1 ? ids.first.flatMap(browser.location(of:)) : nil
    if let folder, let id = ids.first {
      Button("Open") { browser.open(id) }
      FolderMenuItems(location: folder, browser: browser)
      Divider()
      ChangeMenuItems(ids: ids, browser: browser)
    } else {
      if files.count == 1, let file = files.first, let object = file.object, ids.count == 1 {
        if browser.deepSearch != nil {
          Button("Show in Enclosing Folder") { browser.open(file.id) }
        }
        if object.size <= BrowserRow.previewLimit {
          Button("Quick Look") { browser.quickLook(object, versionID: file.versionID) }
        }
      }
      if !files.isEmpty {
        Button("Download…") { browser.download(ids) }
        if files.count == 1 {
          Button("Share Link…") { browser.share(files[0].id) }
        }
        Button("Get Info") { browser.showInfo(ids) }
      }
      if !ids.isEmpty {
        Divider()
        ChangeMenuItems(ids: ids, browser: browser)
        Divider()
        Button("Copy S3 URI") { browser.copyURIs(ids) }
        if !ids.contains(where: \.isFolder) {
          Button("Copy Key") { browser.copyKeys(ids) }
        }
      }
    }
  }
}

/// Rename, Move To and Delete, or Restore for deleted files; disabled with the reason while changes aren't
/// possible.
private struct ChangeMenuItems: View {
  let ids: Set<BrowserRow.ID>
  let browser: BrowserController

  var body: some View {
    let reason = browser.modifyUnavailableReason ?? ""
    if browser.fileRows(for: ids).contains(where: \.isDeleted) {
      // canModify is off in Show Deleted Files, so Restore only needs a connection that allows changes.
      let readOnly = browser.model.selectedProfile?.allowsChanges != true
      Button("Restore") { browser.restore(ids) }
        .disabled(readOnly)
        .help(readOnly ? reason : "")
    } else {
      let unavailable = !browser.canModify
      Button("Rename…") { if let id = ids.first { browser.requestRename(id) } }
        .disabled(unavailable || ids.count != 1)
        .help(reason)
      Button("Move To…") { browser.requestMove(ids) }
        .disabled(unavailable)
        .help(reason)
      #if PRO
        // Reading is enough here; the other connection is the one that has to allow changes.
        Button("Copy to Another Connection…") { browser.requestCopyAcross(ids) }
          .disabled(browser.historyMode != nil)
      #endif
      Button("Delete…", role: .destructive) { browser.requestDelete(ids) }
        .disabled(unavailable)
        .help(reason)
    }
  }
}

/// Folder actions shared by folder context menus and the header.
struct FolderMenuItems: View {
  let location: S3Location
  let browser: BrowserController

  @Environment(\.openWindow) private var openWindow

  var body: some View {
    let inHistory = browser.historyMode != nil
    Button("Upload Files Here…") { browser.uploadFiles(into: location) }
      .disabled(!browser.canModify)
      .help(browser.modifyUnavailableReason ?? "")
    Button("New Folder") { browser.requestNewFolder(in: location) }
      .disabled(!browser.canModify)
      .help(browser.modifyUnavailableReason ?? "")
    Divider()
    Button("Download…") { browser.downloadFolder(location) }
      .disabled(inHistory)
      .help(
        inHistory ? "Folder downloads get current files only. Choose Show Current Files to download." : "")
    if let profileID = browser.model.selectedProfileID {
      let target = InsightTarget(profileID: profileID, location: location)
      Button("Storage Overview…") { openWindow(id: "storage-overview", value: target) }
      Button("Compare with Local Folder…") { openWindow(id: "backup-verify", value: target) }
    }
    Divider()
    Button(browser.model.isFavorite(location) ? "Remove from Favorites" : "Add to Favorites") {
      browser.toggleFavorite(location)
    }
    Button("Copy S3 URI") { browser.copy([location.displayString]) }
  }
}

/// While filtering: how many loaded items match, and a way to search the whole folder.
private struct FilterBar: View {
  let rowCount: Int
  let browser: BrowserController

  var body: some View {
    if !browser.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      let location = browser.model.browser.location
    {
      HStack(spacing: 10) {
        Text("\(rowCount.formatted()) \(rowCount == 1 ? "match" : "matches") among loaded items")
          .foregroundStyle(.secondary)
          .lineLimit(1)
        Spacer(minLength: 8)
        if browser.historyMode == nil {
          Button("Search All of “\(location.displayName)”") { browser.searchAll() }
            .help("Search every file below this folder (Return)")
        }
      }
      .font(.callout)
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
    }
  }
}

/// Under the header while browsing previous versions, or why that stopped.
private struct HistoryBanner: View {
  let browser: BrowserController
  /// Deleted rows on screen; nil while filtering, when they'd count only the matches.
  let deletedCount: Int?

  var body: some View {
    if let mode = browser.historyMode {
      VStack(spacing: 0) {
        HStack(spacing: 10) {
          Image(systemName: mode == .deleted ? "trash" : "clock.arrow.circlepath")
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
          Text(title(mode))
            .lineLimit(1)
          if let history = browser.folderHistory {
            if history.isRunning {
              ProgressView()
              Text("Loading versions…").foregroundStyle(.secondary)
            } else if history.truncated {
              Label {
                Text("Showing the first \(countLabel(history.versions.count, "version"))")
                  .foregroundStyle(.secondary)
              } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
              }
              .lineLimit(1)
            }
          }
          Spacer(minLength: 8)
          if case .asOf = mode {
            Button("Change Date…") { browser.showsAsOfSheet = true }
          }
          Button("Show Current Files") { browser.exitHistory() }
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(.fill.quinary)
        Divider()
      }
    } else if let failure = browser.historyFailure {
      StatusBanner(message: failure.message, isWarning: true, actionTitle: "Dismiss") {
        browser.dismissHistoryFailure()
      }
    }
  }

  private func title(_ mode: HistoryMode) -> String {
    switch mode {
    case .deleted:
      guard let deletedCount, browser.folderHistory?.isRunning == false else {
        return "Showing deleted files"
      }
      return deletedCount == 0 ? "No deleted files in this folder" : countLabel(deletedCount, "deleted file")
    case .asOf(let date):
      return "Showing this folder as of \(date.formatted(date: .abbreviated, time: .shortened))"
    }
  }
}

/// Grid footer: shows progress and requests the next page when it scrolls into view.
struct LoadMoreFooter: View {
  let model: AppModel

  var body: some View {
    if let token = model.browser.nextToken, model.browser.failure == nil {
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("Loading more…").foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity)
      .padding(.bottom, 20)
      .id(token)
      .onAppear { model.loadNextPage() }
    }
  }
}

/// List overlay while the next page loads; the table itself triggers loading from its last row.
struct LoadingMoreIndicator: View {
  let model: AppModel

  var body: some View {
    if model.browser.isLoading, model.browser.nextToken != nil {
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("Loading more…")
      }
      .font(.callout)
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .glassEffect(.regular, in: .capsule)
      .padding(.bottom, 12)
    }
  }
}

struct StatusBanner: View {
  let message: String
  let isWarning: Bool
  let actionTitle: String
  let action: () -> Void

  var body: some View {
    HStack(spacing: 10) {
      if isWarning {
        Label {
          Text(message)
        } icon: {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
      } else {
        ProgressView().controlSize(.small)
        Text(message).lineLimit(1).truncationMode(.middle)
      }
      Spacer(minLength: 8)
      Button(actionTitle, action: action)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }
}

/// Quick Look progress and errors in the content area; the inspector shows them itself when open.
private struct PreviewStatus: View {
  let browser: BrowserController

  var body: some View {
    if !browser.showsInspector {
      if let object = browser.preparingPreview {
        StatusBanner(
          message: "Preparing Quick Look for \((object.key as NSString).lastPathComponent)…",
          isWarning: false, actionTitle: "Cancel"
        ) { browser.cancelPreview() }
      } else if let failure = browser.previewFailure {
        StatusBanner(message: failure.message, isWarning: true, actionTitle: "Dismiss") {
          browser.dismissPreviewFailure()
        }
      }
    }
  }
}

/// What floats over the bottom of the files: transfers, and what can be done with the selection.
private struct ActionBar: View {
  let rows: [BrowserRow]
  let browser: BrowserController
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GlassEffectContainer(spacing: 8) {
      VStack(spacing: 8) {
        if !browser.transfers.all.isEmpty { TransfersBar(browser: browser) }
        if !browser.selection.isEmpty { SelectionBar(rows: rows, browser: browser) }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity)
    }
    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: browser.selection.isEmpty)
    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: browser.transfers.all.isEmpty)
  }
}

extension View {
  /// For a bar that files scroll beneath: without the priority VoiceOver and Voice Control press those files instead
  /// of its buttons. On the bar alone, not the width around it, so the files beside it stay within reach.
  fileprivate func floatsOverFiles() -> some View {
    accessibilityElement(children: .contain).accessibilitySortPriority(1)
  }
}

/// The selected files' actions, the ones people reach for most; the rest stay in the menus.
private struct SelectionBar: View {
  let rows: [BrowserRow]
  let browser: BrowserController

  var body: some View {
    ViewThatFits(in: .horizontal) {
      bar.labelStyle(.titleAndIcon)
      bar.labelStyle(.iconOnly)
    }
    .controlSize(.large)
    .transition(.blurReplace)
  }

  private var bar: some View {
    let ids = browser.selection
    let files = browser.fileRows(for: ids)
    let readOnly = browser.modifyUnavailableReason ?? ""
    return HStack(spacing: 8) {
      HStack(spacing: 2) {
        Button {
          browser.selection = []
        } label: {
          Label("Deselect All", systemImage: "xmark")
            .labelStyle(.iconOnly)
            .frame(width: 28, height: 28)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help("Deselect All")
        Text(summary(ids, files: files))
          .monospacedDigit()
          .lineLimit(1)
          .fixedSize()
      }
      .padding(.leading, 6)
      .padding(.trailing, 14)
      .frame(height: 36)
      .glassEffect(.regular, in: .capsule)
      if files.contains(where: \.isDeleted) {
        Button("Restore", systemImage: "arrow.uturn.backward") { browser.restore(ids) }
          .disabled(browser.model.selectedProfile?.allowsChanges != true)
      } else {
        if ids.count == 1, files.count == 1 {
          Button("Share Link", systemImage: "link") { browser.share(files[0].id) }
            .help("Share Link…")
        }
        if browser.canModify {
          Button("Move", systemImage: "folder") { browser.requestMove(ids) }
            .help("Move To…")
          Button("Delete", systemImage: "trash", role: .destructive) { browser.requestDelete(ids) }
            .help("Delete…")
        }
      }
      Button("Download", systemImage: "arrow.down.to.line") { browser.downloadSelection() }
        .buttonStyle(.glassProminent)
        .disabled(!browser.canDownloadSelection)
        .help("Download…")
    }
    .buttonStyle(.glass)
    .buttonBorderShape(.capsule)
    .floatsOverFiles()
    .accessibilityHint(readOnly)
  }

  /// "aw26-hero.jpg", "3 of 15 files · 12 MB" or "2 folders".
  private func summary(_ ids: Set<BrowserRow.ID>, files: [BrowserRow]) -> String {
    let count = "\(ids.count.formatted()) of \(rows.count.formatted()) selected"
    let bytes = files.reduce(Int64.zero) { $0 + ($1.object?.size ?? 0) }
    return files.isEmpty ? count : "\(count) · \(bytes.formatted(.byteCount(style: .file)))"
  }
}

/// One transfer shows its progress and result inline; several show a summary that opens the list.
private struct TransfersBar: View {
  let browser: BrowserController
  @State private var showsList = false

  var body: some View {
    HStack(spacing: 12) { content }
      .buttonStyle(.glass)
      .padding(.leading, 16)
      .padding(.trailing, 8)
      .frame(minHeight: 44)
      .frame(maxWidth: 640)
      .glassEffect(.regular, in: .rect(cornerRadius: 22))
      .floatsOverFiles()
      .transition(.blurReplace)
  }

  @ViewBuilder
  private var content: some View {
    let transfers = browser.transfers.all
    if transfers.count == 1 {
      TransferRow(transfer: transfers[0], browser: browser)
    } else {
      summary(transfers)
    }
  }

  /// "3 transfers · 2 running" with their combined progress, or how they ended.
  @ViewBuilder
  private func summary(_ transfers: [Transfer]) -> some View {
    let running = transfers.filter(\.isRunning)
    let all = countLabel(transfers.count, "transfer")
    if running.isEmpty {
      let failed = transfers.count { $0.result?.succeeded == false }
      Label {
        Text(failed == 0 ? "\(all) finished" : "\(all) finished · \(failed.formatted()) failed")
      } icon: {
        Image(systemName: failed == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
          .foregroundStyle(failed == 0 ? Color.green : Color.orange)
      }
      .font(.callout)
    } else {
      TransferProgressBar(progress: Self.combined(running))
        .accessibilityLabel("Transfers")
      Text("\(all) · \(running.count.formatted()) running")
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
    }
    Spacer(minLength: 8)
    Button("Show All", systemImage: "chevron.up") { showsList.toggle() }
      .popover(isPresented: $showsList, arrowEdge: .top) { TransfersList(browser: browser) }
      // Closed with the summary, so it doesn't reopen by itself when several transfers run again.
      .onDisappear { showsList = false }
  }

  /// Running transfers as one: their files and bytes added up.
  private static func combined(_ transfers: [Transfer]) -> BatchDownloadProgress {
    BatchDownloadProgress(
      completedFiles: transfers.reduce(0) { $0 + $1.progress.completedFiles },
      totalFiles: transfers.reduce(0) { $0 + $1.progress.totalFiles },
      receivedBytes: transfers.reduce(0) { $0 + $1.progress.receivedBytes },
      totalBytes: transfers.reduce(0) { $0 + $1.progress.totalBytes })
  }

}

/// Every transfer, oldest first, each with its own Cancel or result actions.
private struct TransfersList: View {
  let browser: BrowserController

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(spacing: 0) {
          ForEach(browser.transfers.all) { transfer in
            if transfer.id != browser.transfers.all.first?.id { Divider() }
            HStack(spacing: 12) { TransferRow(transfer: transfer, browser: browser) }
              .padding(.vertical, 8)
          }
        }
        .padding(.horizontal, 16)
      }
      .frame(maxHeight: 320)
      .fixedSize(horizontal: false, vertical: true)
      Divider()
      HStack {
        Spacer()
        Button("Clear Finished") { browser.transfers.clearFinished() }
          .disabled(browser.transfers.all.allSatisfy(\.isRunning))
      }
      .padding(12)
    }
    .frame(width: 520)
    // The bar's glass buttons don't belong on the popover's own surface.
    .buttonStyle(.automatic)
    .controlSize(.small)
  }
}

/// One transfer's progress and Cancel, then its result with Copy Failed Keys, Show in Finder and Dismiss.
private struct TransferRow: View {
  let transfer: Transfer
  let browser: BrowserController

  var body: some View {
    if let result = transfer.result {
      Label {
        Text(result.message).lineLimit(1).truncationMode(.middle)
      } icon: {
        Image(systemName: result.succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
          .foregroundStyle(result.succeeded ? Color.green : Color.orange)
      }
      .font(.callout)
      Spacer(minLength: 8)
      if !result.failedKeys.isEmpty {
        Button("Copy Failed Keys") { browser.copy(result.failedKeys) }
      }
      if let reveal = result.reveal {
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([reveal]) }
      }
      Button("Dismiss") { browser.transfers.dismiss(transfer.id) }
    } else {
      TransferProgressBar(progress: transfer.progress)
        .accessibilityLabel(Self.verb(transfer.kind))
      Text(Self.describe(transfer.kind, transfer.progress, name: transfer.name))
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .truncationMode(.middle)
      Spacer(minLength: 8)
      Button("Cancel") { browser.transfers.cancel(transfer.id) }
    }
  }

  private static func verb(_ kind: TransferKind) -> String {
    switch kind {
    case .download: "Downloading"
    case .upload: "Uploading"
    case .move: "Moving"
    case .copy: "Copying"
    case .restore: "Restoring"
    case .delete: "Deleting"
    }
  }

  /// "Downloading photo.jpg · 1 MB of 3 MB", "Uploading 1 MB of 3 MB · 2 of 5 files", "Deleting 3 of 40 files",
  /// "Moving photos · Listing files…".
  private static func describe(_ kind: TransferKind, _ progress: BatchDownloadProgress, name: String?)
    -> String
  {
    let action = verb(kind)
    guard progress.totalFiles > 0 else {
      return name.map { "\(action) \($0) · Listing files…" } ?? "Listing files…"
    }
    let bytes =
      progress.totalBytes > 0
      ? "\(progress.receivedBytes.formatted(.byteCount(style: .file))) of \(progress.totalBytes.formatted(.byteCount(style: .file)))"
      : nil
    let files = "\(progress.completedFiles.formatted()) of \(countLabel(progress.totalFiles, "file"))"
    let details = [name, bytes, progress.totalFiles > 1 ? files : nil].compactMap { $0 }
    return details.isEmpty ? "\(action)…" : "\(action) \(details.joined(separator: " · "))"
  }
}

/// The toolbar's search field, only while there is a folder to search.
private struct FolderSearch: ViewModifier {
  @Bindable var browser: BrowserController
  let focus: FocusState<Bool>.Binding

  func body(content: Content) -> some View {
    if let location = browser.model.browser.location {
      content
        .searchable(
          text: $browser.searchText, placement: .toolbar, prompt: Text("Search \(location.displayName)")
        )
        .searchFocused(focus)
    } else {
      content
    }
  }
}

private struct TransferProgressBar: View {
  let progress: BatchDownloadProgress

  var body: some View {
    Group {
      if let fraction = progress.fraction {
        ProgressView(value: fraction)
      } else {
        ProgressView()  // Listing a folder before the transfer starts.
      }
    }
    .progressViewStyle(.linear)
    .frame(width: 140)
  }
}
