import AppKit
import BucketdeckCore
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

extension BrowserController {
  func dragItem(_ row: BrowserRow) -> S3FileDrag {
    let source = model.downloadSource()
    return S3FileDrag(
      id: row.id, model: model, source: source, object: row.object, versionID: row.versionID,
      reference: reference(to: row, in: source))
  }

  /// Every listed item among `ids`: files also drag out to Finder, folders only move inside the app.
  func dragItems(_ ids: [BrowserRow.ID]) -> [S3FileDrag] {
    let source = model.downloadSource()
    return listedRows(for: Set(ids)).map {
      S3FileDrag(
        id: $0.id, model: model, source: source, object: $0.object, versionID: $0.versionID,
        reference: reference(to: $0, in: source))
    }
  }

  private func reference(to row: BrowserRow, in source: AppModel.DownloadSource?) -> S3ItemReference? {
    // Old versions stay where they are; drop targets check that changes are allowed.
    guard let source, row.versionID == nil else { return nil }
    return S3ItemReference(
      profileID: source.profile.id, bucket: source.bucket, isFolder: row.isFolder, key: row.id.key)
  }

  /// A drop on `folder`: browser items move there (copy with `copying`, ⌥ held by default), Finder files and
  /// folders upload there. False when ignored.
  @discardableResult
  func accept(
    _ drops: [BrowserDrop], into folder: S3Location, copying: Bool = NSEvent.modifierFlags.contains(.option)
  ) -> Bool {
    let items = drops.compactMap { if case .item(let item) = $0 { item } else { nil } }
    guard items.isEmpty else { return dropItems(items, into: folder, copying: copying) }
    let urls = drops.compactMap { if case .file(let url) = $0 { url } else { nil } }
    guard canModify, !urls.isEmpty else { return false }
    upload(urls, into: folder)
    return true
  }

  /// Drop cursor for browser drop targets: Finder files show copy (they upload); the app's own items show move,
  /// or copy while ⌥ is held.
  static func dropConfiguration(_ session: DropSession) -> DropConfiguration {
    DropConfiguration(
      operation: session.localSession == nil || NSEvent.modifierFlags.contains(.option) ? .copy : .move)
  }

  private func dropItems(_ items: [S3ItemReference], into destination: S3Location, copying: Bool) -> Bool {
    guard canModify, let location = model.browser.location, let profileID = model.selectedProfileID else {
      return false
    }
    let ids = Set(
      items.filter { $0.profileID == profileID && $0.bucket == location.bucket }
        .map { BrowserRow.ID(isFolder: $0.isFolder, key: $0.key) })
    // Dropped back into their own folder, or a folder onto itself: nothing to do, like Finder.
    let destinationFolder = BrowserRow.ID(isFolder: true, key: Array(destination.prefix.utf8))
    guard destination.prefix != location.prefix, !ids.contains(destinationFolder) else { return false }
    let rows = listedRows(for: ids)
    guard !rows.isEmpty else { return false }
    Task {
      let target = MoveTarget(ids: Set(rows.map(\.id)), names: rows.map(\.name))
      if let problem = await move(target, to: destination, copying: copying) {
        transfers.showFailure(copying ? .copy : .move, problem)
      }
    }
    return true
  }
}

extension UTType {
  /// Files and folders dragged inside Bucketdeck; declared in Info.plist.
  static let bucketdeckItem = UTType(exportedAs: "dev.openbucket.item")
}

/// A browser item dragged inside the app: enough to move it, none of its data.
struct S3ItemReference: Codable, Hashable, Sendable, Transferable {
  let profileID: UUID
  let bucket: String
  let isFolder: Bool
  /// Key bytes, like `BrowserRow.ID`, so keys that differ only in Unicode normalization stay apart.
  let key: [UInt8]

  static var transferRepresentation: some TransferRepresentation {
    CodableRepresentation(contentType: .bucketdeckItem)
  }
}

/// What browser drop targets accept: the app's own items (moved) or files and folders from Finder (uploaded).
enum BrowserDrop: Transferable, Sendable {
  case item(S3ItemReference)
  case file(URL)

  static var transferRepresentation: some TransferRepresentation {
    // Own items first, so a drag that also offers a file for Finder is still taken as a move.
    ProxyRepresentation(importing: { (item: S3ItemReference) in BrowserDrop.item(item) })
    ProxyRepresentation(importing: { (url: URL) in BrowserDrop.file(url) })
  }
}

/// Drag-out to Finder: the object is downloaded when the drop asks for the file. Inside the app the drag also
/// carries `reference`, which drop targets use to move the item instead.
struct S3FileDrag: Transferable, Identifiable, Sendable {
  let id: BrowserRow.ID
  let model: AppModel
  let source: AppModel.DownloadSource?
  /// Nil for folders, which have no file representation.
  let object: ObjectSummary?
  let versionID: String?
  /// Nil when the item can't be moved (old versions, search results, no open bucket).
  let reference: S3ItemReference?

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(exportedContentType: .data) { item in
      guard let object = item.object, let source = item.source else {
        throw S3Failure(category: .unknown, message: "Open a bucket before dragging files.")
      }
      // shortcut: the private temp copy is left for the OS to purge because we can't tell when the
      // receiver has finished copying it; track and sweep on quit if temp usage ever matters.
      return SentTransferredFile(
        try await item.model.downloadToPrivateTemp(
          object, versionID: item.versionID, from: source, maximumBytes: .max))
    }
    .exportingCondition { $0.object != nil }
    .suggestedFileName { item in item.object.map { PreviewFileName.from(objectKey: $0.key) } }
    ProxyRepresentation(exporting: { (item: S3FileDrag) in
      guard let reference = item.reference else { throw CancellationError() }
      return reference
    })
    .exportingCondition { $0.reference != nil }
  }
}
