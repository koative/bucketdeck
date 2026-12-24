import AppKit
import BucketdeckCore

extension BrowserController {
  /// One item, or files among several. Folder downloads fetch current files, so not in history modes.
  var canDownloadSelection: Bool {
    selection.contains { !$0.isFolder } || (selection.count == 1 && historyMode == nil)
  }

  func downloadSelection() {
    download(selection)
  }

  /// A single folder → folder download; otherwise the files among `ids`, each at its row's version.
  func download(_ ids: Set<BrowserRow.ID>) {
    if ids.count == 1, let folder = ids.first.flatMap(location(of:)) {
      downloadFolder(folder)
      return
    }
    let rows = fileRows(for: ids)
    guard !rows.isEmpty, let source = model.downloadSource() else { return }
    if rows.count == 1, let object = rows[0].object {
      save(object, versionID: rows[0].versionID, from: source)
    } else {
      let versionIDs = Dictionary(
        rows.compactMap { row in row.versionID.map { (row.id.key, $0) } },
        uniquingKeysWith: { first, _ in first })
      save(rows.compactMap(\.object), versionIDs: versionIDs, from: source)
    }
  }

  /// One file at `versionID` (nil = current) through a save panel.
  func download(_ object: ObjectSummary, versionID: String?) {
    guard let source = model.downloadSource() else { return }
    save(object, versionID: versionID, from: source)
  }

  /// Recreates the folder and everything below it inside a chosen local folder. Current files only, so
  /// not offered in history modes.
  func downloadFolder(_ location: S3Location) {
    guard historyMode == nil, let source = model.downloadSource() else { return }
    let name = location.displayName
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.prompt = "Download"
    panel.message = "Bucketdeck will create a folder named “\(name)” here with everything inside it."
    Task {
      guard let directory = await choose(panel) else { return }
      transfers.start(.download, name: name, .preparing) { transfer in
        let result = try await FolderDownloader(repository: self.model.repository).download(
          location, from: source, into: directory
        ) { transfer.progress = $0 }
        return TransferResult(result)
      }
    }
  }

  private func save(_ object: ObjectSummary, versionID: String?, from source: AppModel.DownloadSource) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = PreviewFileName.from(objectKey: object.key)
    panel.canCreateDirectories = true
    Task {
      guard let destination = await choose(panel) else { return }
      let name = destination.lastPathComponent
      let total = object.size
      let initial = BatchDownloadProgress(
        completedFiles: 0, totalFiles: 1, receivedBytes: 0, totalBytes: total)
      transfers.start(.download, name: name, initial) { transfer in
        try await self.model.download(
          object, versionID: versionID, from: source, to: destination, maximumBytes: .max
        ) { bytes in
          transfer.progress = BatchDownloadProgress(
            completedFiles: 0, totalFiles: 1, receivedBytes: bytes, totalBytes: total)
        }
        return TransferResult(
          message: "Downloaded \(name)", succeeded: true, reveal: destination, failedKeys: [])
      }
    }
  }

  private func save(
    _ objects: [ObjectSummary], versionIDs: [[UInt8]: String], from source: AppModel.DownloadSource
  ) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.prompt = "Download"
    panel.message = "Bucketdeck will create a new folder here for the \(countLabel(objects.count, "file"))."
    Task {
      guard let directory = await choose(panel) else { return }
      let total = objects.reduce(Int64.zero) { $0 + $1.size }
      let initial = BatchDownloadProgress(
        completedFiles: 0, totalFiles: objects.count, receivedBytes: 0, totalBytes: total)
      transfers.start(.download, name: nil, initial) { transfer in
        let result = try await self.model.downloadSelected(
          objects, versionIDs: versionIDs, from: source, into: directory
        ) { transfer.progress = $0 }
        return TransferResult(result)
      }
    }
  }

  /// Sheet on the browser window (app-modal when it's closed); the chosen URL, nil when cancelled.
  func choose(_ panel: NSSavePanel) async -> URL? {
    let response: NSApplication.ModalResponse
    if let window, window.isVisible {
      response = await panel.beginSheetModal(for: window)
    } else {
      response = panel.runModal()
    }
    return response == .OK ? panel.url : nil
  }
}
