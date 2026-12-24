import AppKit
import BucketdeckCore

extension BrowserController {
  /// Help text for disabled write commands; nil when changes are allowed.
  var modifyUnavailableReason: String? {
    guard let profile = model.selectedProfile, model.browser.location != nil else {
      return "Open a bucket to make changes."
    }
    if !profile.allowsChanges {
      return "This connection is read-only. Edit the connection and turn on Allow Changes."
    }
    if historyMode != nil { return "Return to the current files to make changes." }
    if deepSearch != nil { return "Clear the search to make changes." }
    return nil
  }

  /// The connection allows changes and a bucket folder (not history or search results) is shown.
  var canModify: Bool { modifyUnavailableReason == nil }

  /// The connection to write with; nil unless it allows changes. Every write checks this itself.
  private func writeSource() -> AppModel.DownloadSource? {
    guard let source = model.downloadSource(), source.profile.allowsChanges else { return nil }
    return source
  }

  /// Connection and folder a write prompt was asked for; an answer arriving after either changed is dropped.
  private var writeContext: (UUID?, S3Location?) { (model.selectedProfileID, model.browser.location) }

  private func changes(_ source: AppModel.DownloadSource) -> ObjectChanges {
    ObjectChanges(repository: model.repository, source: source)
  }

  private static let notReady = "The connection isn’t ready yet. Try again in a moment."

  /// Shared by the New Folder and Rename sheets; nil when `name` is valid.
  func validateName(_ name: String) -> String? {
    ObjectChanges.nameProblem(name)
  }

  /// Open panel for files and folders to upload into `location` (nil = the current folder).
  func uploadFiles(into location: S3Location? = nil) {
    guard canModify, let location = location ?? model.browser.location else { return }
    let panel = NSOpenPanel()
    panel.canChooseFiles = true
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = true
    panel.prompt = "Upload"
    panel.message = "Choose files and folders to upload to “\(location.displayName)”."
    Task {
      guard await choose(panel) != nil else { return }
      upload(panel.urls, into: location)
    }
  }

  /// Uploads files, and folders with everything inside, into `location`; taken names go to `conflict`.
  func upload(_ urls: [URL], into location: S3Location) {
    guard canModify, !urls.isEmpty, let source = writeSource(),
      location.bucket == source.bucket
    else { return }
    let changes = changes(source)
    transfers.start(.upload, name: urls.count == 1 ? urls[0].lastPathComponent : nil, .preparing) {
      transfer in
      let plan = try await changes.uploadPlan(urls, into: location.prefix) {
        await self.transfers.askConflict(for: transfer, key: $0, remaining: $1)
      }
      guard let items = plan else { throw CancellationError() }
      let result = await changes.upload(items) { transfer.progress = $0 }
      let file = items.count == 1 && items[0].source != nil && location == self.model.browser.location
      self.finishWrite(selecting: file ? BrowserRow.ID(isFolder: false, key: Array(items[0].key.utf8)) : nil)
      return TransferResult(result, "Uploaded")
    }
  }

  /// New Folder sheet for `location` (nil = the current folder).
  func requestNewFolder(in location: S3Location? = nil) {
    guard canModify else { return }
    newFolderParent = location ?? model.browser.location
  }

  /// Creates the folder marker "<parent>name/"; nil on success, else what went wrong.
  func createFolder(named name: String, in parent: S3Location) async -> String? {
    guard canModify, let source = writeSource(), parent.bucket == source.bucket else {
      return modifyUnavailableReason ?? "Open “\(parent.bucket)” to make changes there."
    }
    if let problem = validateName(name) { return problem }
    let key = parent.prefix + name + "/"
    do {
      guard try await !changes(source).exists(prefix: key) else {
        return "A folder named “\(name)” already exists here."
      }
      try await model.repository.putEmptyObject(
        profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: key)
    } catch {
      return AppModel.failure(for: error).message
    }
    newFolderParent = nil
    finishWrite(
      selecting: parent == model.browser.location ? BrowserRow.ID(isFolder: true, key: Array(key.utf8)) : nil)
    return nil
  }

  func requestRename(_ id: BrowserRow.ID) {
    guard canModify, let row = listedRows(for: [id]).first else { return }
    renameTarget = RenameTarget(id: id, name: row.name, isFolder: row.isFolder)
  }

  /// Renames a file, or every object below a folder, as a transfer; nil once started, else why not. A taken name
  /// is refused rather than replaced.
  func rename(_ target: RenameTarget, to newName: String) async -> String? {
    guard canModify, let source = writeSource() else { return modifyUnavailableReason ?? Self.notReady }
    if let problem = validateName(newName) { return problem }
    guard !newName.utf8.elementsEqual(target.name.utf8) else {
      renameTarget = nil
      return nil
    }
    guard let row = listedRows(for: [target.id]).first else { return "“\(target.name)” is no longer here." }
    let newKey = ObjectChanges.parentPrefix(of: row.fullKey) + newName + (row.isFolder ? "/" : "")
    let changes = changes(source)
    let items: [CopyItem]
    do {
      guard let planned = try await changes.renamePlan(row, to: newKey) else {
        return "An item named “\(newName)” already exists in this folder."
      }
      items = planned
    } catch {
      return AppModel.failure(for: error).message
    }
    guard !items.isEmpty else { return "“\(target.name)” is no longer here." }
    renameTarget = nil
    let location = model.browser.location
    transfers.start(.move, name: target.name, .preparing) { transfer in
      let result = await changes.copy(items, deletingSources: true) { transfer.progress = $0 }
      self.finishWrite(
        selecting: location == self.model.browser.location
          ? BrowserRow.ID(isFolder: row.isFolder, key: Array(newKey.utf8)) : nil)
      guard result.cancelled || !result.failedKeys.isEmpty else {
        return TransferResult(
          message: "Renamed to “\(newName)”", succeeded: true, reveal: nil, failedKeys: [])
      }
      return TransferResult(result, "Renamed")
    }
    return nil
  }

  func requestMove(_ ids: Set<BrowserRow.ID>) {
    let rows = listedRows(for: ids)
    guard canModify, !rows.isEmpty else { return }
    moveTarget = MoveTarget(ids: Set(rows.map(\.id)), names: rows.map(\.name))
  }

  /// Moves the items into `destination` (same bucket) as a transfer, or with `copying` copies them there; nil once
  /// started, else why not.
  func move(_ target: MoveTarget, to destination: S3Location, copying: Bool = false) async -> String? {
    guard canModify, let source = writeSource() else { return modifyUnavailableReason ?? Self.notReady }
    guard destination.bucket == source.bucket else {
      return "Items can only be \(copying ? "copied" : "moved") within “\(source.bucket)”."
    }
    let rows = listedRows(for: target.ids)
    guard !rows.isEmpty else { return "These items are no longer here." }
    let prefix =
      destination.prefix.isEmpty || ObjectChanges.isMarker(destination.prefix)
      ? destination.prefix : destination.prefix + "/"
    if let problem = ObjectChanges.moveProblem(rows, to: prefix) { return problem }
    moveTarget = nil
    let changes = changes(source)
    transfers.start(copying ? .copy : .move, name: rows.count == 1 ? rows[0].name : nil, .preparing) {
      transfer in
      let plan = try await changes.movePlan(rows, to: prefix) {
        await self.transfers.askConflict(for: transfer, key: $0, remaining: $1)
      }
      guard let items = plan else { throw CancellationError() }
      let result = await changes.copy(items, deletingSources: !copying) { transfer.progress = $0 }
      self.finishWrite()
      return TransferResult(result, copying ? "Copied" : "Moved")
    }
    return nil
  }

  /// Asks for confirmation through `deleteConfirmation`, worded by the bucket's versioning.
  func requestDelete(_ ids: Set<BrowserRow.ID>) {
    let rows = listedRows(for: ids)
    guard canModify, !rows.isEmpty, let source = writeSource() else { return }
    let title = rows.count == 1 ? "Delete “\(rows[0].name)”?" : "Delete \(rows.count.formatted()) items?"
    let context = writeContext
    Task {
      let versioning = try? await model.repository.bucketVersioning(
        profile: source.profile, credentials: source.credentials, bucket: source.bucket)
      guard canModify, writeContext == context else { return }
      deleteConfirmation = DeleteConfirmation(ids: Set(rows.map(\.id)), title: title, versioning: versioning)
    }
  }

  /// Deletes the confirmed files and everything below the confirmed folders, as a transfer.
  func confirmDelete(_ confirmation: DeleteConfirmation) {
    deleteConfirmation = nil
    let rows = listedRows(for: confirmation.ids)
    guard canModify, !rows.isEmpty, let source = writeSource() else { return }
    let changes = changes(source)
    transfers.start(.delete, name: rows.count == 1 ? rows[0].name : nil, .preparing) { transfer in
      var objects: [ObjectSummary] = []
      for row in rows { objects += try await changes.objects(in: row) }
      let result = await changes.delete(objects) { transfer.progress = $0 }
      self.finishWrite()
      return TransferResult(result, "Deleted")
    }
  }

  /// Deleted rows with a version to bring back.
  private func restorableRows(_ ids: Set<BrowserRow.ID>) -> [BrowserRow] {
    fileRows(for: ids).filter { $0.isDeleted && $0.versionID != nil }
  }

  /// Works in history modes, unlike `canModify`.
  var canRestoreSelection: Bool {
    model.selectedProfile?.allowsChanges == true && !restorableRows(selection).isEmpty
  }

  func restore(_ version: ObjectVersion) {
    guard !version.isDeleteMarker else { return }
    restoreVersions([
      CopyItem(
        sourceKey: version.key, sourceVersionID: version.versionID, size: version.size,
        destinationKey: version.key)
    ])
  }

  /// Deleted rows (Show Deleted Files) come back at their row's version.
  func restore(_ ids: Set<BrowserRow.ID>) {
    restoreVersions(
      restorableRows(ids).compactMap { row in
        row.object.map {
          CopyItem(sourceKey: $0.key, sourceVersionID: row.versionID, size: $0.size, destinationKey: $0.key)
        }
      })
  }

  /// Copies versions onto their own keys, making them current; history is kept.
  private func restoreVersions(_ items: [CopyItem]) {
    guard !items.isEmpty, let source = writeSource() else { return }
    let changes = changes(source)
    let initial = BatchDownloadProgress(
      completedFiles: 0, totalFiles: items.count, receivedBytes: 0,
      totalBytes: items.reduce(Int64.zero) { $0 + $1.size })
    let name = items.count == 1 ? ObjectChanges.name(of: items[0].sourceKey) : nil
    transfers.start(.restore, name: name, initial) { transfer in
      let result = await changes.copy(items, deletingSources: false) { transfer.progress = $0 }
      self.finishWrite()
      return TransferResult(result, "Restored")
    }
  }

  /// Loads the object's headers and tags, then opens `metadataTarget`.
  func requestEditMetadata(_ object: ObjectSummary) {
    guard canModify, let source = writeSource() else { return }
    let context = writeContext
    Task {
      do {
        let details = try await model.repository.objectDetails(
          profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: object.key,
          versionID: nil)
        guard writeContext == context else { return }
        metadataTarget = MetadataTarget(object: object, headers: ObjectHeaders(details), tags: details.tags)
      } catch {
        transfers.showFailure(
          .copy,
          "Couldn’t read the metadata of “\(ObjectChanges.name(of: object.key))”. "
            + AppModel.failure(for: error).message)
      }
    }
  }

  /// Replaces the headers (copy onto itself) and tags that changed; nil on success, else what went wrong.
  func saveMetadata(_ target: MetadataTarget, headers: ObjectHeaders, tags: [String: String]?) async
    -> String?
  {
    guard canModify, let source = writeSource() else { return modifyUnavailableReason ?? Self.notReady }
    let key = target.object.key
    let headersChanged = headers != target.headers
    let newTags = target.tags == nil || tags == target.tags ? nil : tags
    var wrote = false
    do {
      if headersChanged {
        try await model.repository.copyObject(
          profile: source.profile, credentials: source.credentials, bucket: source.bucket, sourceKey: key,
          sourceVersionID: nil, destinationKey: key, headers: headers)
        wrote = true
      }
      if let newTags {
        try await model.repository.putObjectTags(
          profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: key,
          tags: newTags)
        wrote = true
      }
    } catch {
      if wrote { finishWrite() }
      return AppModel.failure(for: error).message
    }
    metadataTarget = nil
    if wrote { finishWrite() }
    return nil
  }
}
