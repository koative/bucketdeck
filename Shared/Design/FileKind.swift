import BucketdeckCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum FileKind: CaseIterable {
  case folder, image, video, audio, archive, document, other

  /// Asking the system for a type is slow enough to notice when every tile redraws. It starts with the camera formats
  /// the system doesn't know.
  private static var known: [String: FileKind] = ["braw": .video, "r3d": .video, "mxf": .video]

  init(_ node: StorageSummary.Node) {
    self.init(name: node.name, isFolder: node.isFolder)
  }

  init(name: String, isFolder: Bool) {
    guard !isFolder else {
      self = .folder
      return
    }
    self.init(fileExtension: (name as NSString).pathExtension)
  }

  init(fileExtension: String) {
    if let known = Self.known[fileExtension] {
      self = known
      return
    }
    defer { Self.known[fileExtension] = self }
    let type = UTType(filenameExtension: fileExtension)
    self =
      switch type {
      case let type? where type.conforms(to: .image): .image
      case let type? where type.conforms(to: .movie): .video
      case let type? where type.conforms(to: .audio): .audio
      case let type? where type.conforms(to: .archive): .archive
      case let type?
      where [.text, .pdf, .presentation, .spreadsheet].contains(where: { type.conforms(to: $0) }):
        .document
      default: .other
      }
  }

  var title: String {
    switch self {
    case .folder: "Folders"
    case .image: "Images"
    case .video: "Videos"
    case .audio: "Audio"
    case .archive: "Archives"
    case .document: "Documents"
    case .other: "Other files"
    }
  }

  /// VoiceOver's name for one item.
  var singular: String {
    switch self {
    case .folder: "Folder"
    case .image: "Image"
    case .video: "Video"
    case .audio: "Audio"
    case .archive: "Archive"
    case .document: "Document"
    case .other: "File"
    }
  }

  var symbol: String {
    switch self {
    case .folder: "folder.fill"
    case .image: "photo"
    case .video: "film"
    case .audio: "waveform"
    case .archive: "archivebox"
    case .document: "doc.text"
    case .other: "doc"
    }
  }

  /// The cards in the app icon are the first three: a photo, a video and a sound.
  var color: Color {
    switch self {
    case .image: Color(.displayP3, red: 0.49, green: 0.27, blue: 0.96)
    case .video: Color(.displayP3, red: 0.96, green: 0.32, blue: 0.31)
    case .audio: Color(.displayP3, red: 0.95, green: 0.60, blue: 0.05)
    case .archive: Color(.displayP3, red: 0.04, green: 0.58, blue: 0.58)
    case .folder, .document: Color(.displayP3, red: 0.08, green: 0.47, blue: 0.98)
    case .other: .gray
    }
  }
}
