import BucketdeckCore
import Foundation

// What the browser's sheets and prompts are opened with.

struct EditorTarget: Identifiable {
  let id = UUID()
  let profile: ConnectionProfile?
  /// The service a new connection starts with.
  var provider = ProviderPreset.amazon
}

struct RenameTarget: Identifiable {
  let id: BrowserRow.ID
  let name: String
  let isFolder: Bool
}

struct MoveTarget: Identifiable {
  let id = UUID()
  let ids: Set<BrowserRow.ID>
  let names: [String]
}

struct DeleteConfirmation: Identifiable {
  let id = UUID()
  let ids: Set<BrowserRow.ID>
  /// "Delete “photo.jpg”?" or "Delete 3 items?".
  let title: String
  /// Nil when unknown.
  let versioning: BucketVersioning?
}

struct MetadataTarget: Identifiable {
  let id = UUID()
  let object: ObjectSummary
  let headers: ObjectHeaders
  /// Nil when tagging is unsupported or denied: tags aren't editable then.
  let tags: [String: String]?
}

struct PreviewFailure {
  let id: BrowserRow.ID
  let message: String
}

struct ShareTarget: Identifiable {
  let object: ObjectSummary
  let versionID: String?
  let id = UUID()
}
