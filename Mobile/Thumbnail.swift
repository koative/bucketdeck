import BucketdeckCore
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// A file's picture, or its kind's symbol while there is none.
struct Thumbnail: View {
  let row: BrowserRow
  let source: AppModel.DownloadSource?
  var symbolSize: CGFloat = 28

  @Environment(AppModel.self) private var app
  @AppStorage("showsPreviews") private var showsPreviews = true
  @State private var image: UIImage?

  private static let cache: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.countLimit = 300
    return cache
  }()
  /// Files that gave no picture; not asked for again until the app restarts.
  private static var failed = Set<String>()

  private var key: String? {
    guard let source, let object = row.object else { return nil }
    return "\(source.profile.id)|\(source.bucket)|\(object.key)|\(row.versionID ?? "")|\(object.eTag ?? "")"
  }

  var body: some View {
    let kind = FileKind(name: row.name, isFolder: row.isFolder)
    let shown = image ?? key.flatMap { Self.cache.object(forKey: $0 as NSString) }
    ZStack {
      if let shown {
        Image(uiImage: shown).resizable().scaledToFill().transition(.opacity)
      } else {
        kind.color.opacity(0.14)
        Image(systemName: kind.symbol).font(.system(size: symbolSize)).foregroundStyle(kind.color)
      }
    }
    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    .clipped()
    .task(id: key) { await load() }
    .accessibilityHidden(true)
  }

  private func load() async {
    // A cell can turn into another version of its file; the picture must follow.
    image = key.flatMap { Self.cache.object(forKey: $0 as NSString) }
    guard image == nil, showsPreviews, let key, let source, let object = row.object, row.isVisual,
      !Self.failed.contains(key)
    else { return }
    do {
      var found: UIImage?
      if row.versionID == nil, object.size > BrowserRow.thumbnailLimit {
        // Camera files carry a small picture in their first bytes, so big ones needn't be downloaded.
        let data = try await app.repository.readObjectBytes(
          profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: object.key,
          range: 0..<ImageMetadata.prefixLength)
        found = await Task.detached { ImageMetadata.read(data).thumbnail }.value.map(UIImage.init(cgImage:))
      } else if object.size <= BrowserRow.thumbnailLimit {
        let file = try await app.downloadToPrivateTemp(
          object, versionID: row.versionID, from: source, maximumBytes: BrowserRow.thumbnailLimit)
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let request = QLThumbnailGenerator.Request(
          fileAt: file, size: CGSize(width: 420, height: 420), scale: 1, representationTypes: .thumbnail)
        found = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage
      }
      guard !Task.isCancelled else { return }
      guard let found else {
        Self.failed.insert(key)
        return
      }
      Self.cache.setObject(found, forKey: key as NSString)
      withAnimation(.easeOut(duration: 0.2)) { image = found }
    } catch {}  // Offline or cancelled: the symbol stays and the next appearance tries again.
  }
}
