import BucketdeckCore
import CoreTransferable
import UniformTypeIdentifiers

/// A file in a bucket that the share sheet downloads only once an app or person has been chosen for it.
struct RemoteFile: Transferable, Sendable {
  let object: ObjectSummary
  let versionID: String?
  let source: AppModel.DownloadSource
  let app: AppModel

  private var type: UTType {
    UTType(filenameExtension: (object.key as NSString).pathExtension) ?? .data
  }

  /// The kinds other apps treat specially, such as "Save Image"; everything else is shared as a plain file.
  static var transferRepresentation: some TransferRepresentation {
    file(.jpeg)
    file(.png)
    file(.heic)
    file(.quickTimeMovie)
    file(.mpeg4Movie)
    file(.pdf)
    FileRepresentation(exportedContentType: .data) { SentTransferredFile(try await $0.download()) }
      .suggestedFileName { PreviewFileName.from(objectKey: $0.object.key) }
  }

  private static func file(_ type: UTType) -> some TransferRepresentation<RemoteFile> {
    FileRepresentation(exportedContentType: type) { SentTransferredFile(try await $0.download()) }
      .exportingCondition { $0.type.conforms(to: type) }
      .suggestedFileName { PreviewFileName.from(objectKey: $0.object.key) }
  }

  /// The system copies the file out of the temporary folder. Nobody says when, so it is emptied at the next launch.
  private func download() async throws -> URL {
    try await app.downloadToPrivateTemp(object, versionID: versionID, from: source, maximumBytes: .max)
  }
}

/// A photo or video from the library, copied out of it so it can be uploaded.
struct PickedFile: Transferable {
  let url: URL

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .item) { received in
      let folder = URL.temporaryDirectory.appending(path: "Bucketdeck-\(UUID().uuidString)")
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let copy = folder.appending(path: received.file.lastPathComponent)
      try FileManager.default.copyItem(at: received.file, to: copy)
      return PickedFile(url: copy)
    }
  }
}
