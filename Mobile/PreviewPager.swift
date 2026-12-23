import AVKit
import BucketdeckCore
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Files full screen, one swipe apart.
struct PreviewPager: View {
  let rows: [BrowserRow]
  let source: AppModel.DownloadSource
  let target: InsightTarget
  /// The file on screen, so the folder can zoom back to the right one.
  @Binding var shown: BrowserRow.ID?

  @Environment(AppModel.self) private var app
  @Environment(TransferCenter.self) private var transfers
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var scheme
  @State private var position: BrowserRow.ID?
  @State private var showsChrome = true
  /// What the bars cover. The pages run under them, so text needs to know.
  @State private var bars = EdgeInsets()
  @State private var info: BrowserRow?
  @State private var link: BrowserRow?
  @State private var asksToDelete = false

  init(
    rows: [BrowserRow], start: BrowserRow.ID, source: AppModel.DownloadSource, target: InsightTarget,
    shown: Binding<BrowserRow.ID?>
  ) {
    self.rows = rows
    self.source = source
    self.target = target
    _shown = shown
    _position = State(initialValue: start)
  }

  private var row: BrowserRow? { rows.first { $0.id == position } }

  var body: some View {
    ScrollView(.horizontal) {
      LazyHStack(spacing: 0) {
        ForEach(rows) { row in
          PreviewPage(row: row, source: source, isCurrent: row.id == position, bars: bars)
            .containerRelativeFrame([.horizontal, .vertical])
        }
      }
      .scrollTargetLayout()
    }
    .scrollTargetBehavior(.paging)
    .scrollPosition(id: $position)
    .scrollIndicators(.hidden)
    .ignoresSafeArea()
    // Without the bars the background is black, so a text file needs light letters.
    .environment(\.colorScheme, showsChrome ? scheme : .dark)
    .onGeometryChange(for: EdgeInsets.self) {
      $0.safeAreaInsets
    } action: {
      // Kept while the bars are hidden, so the text doesn't jump.
      if showsChrome { bars = $0 }
    }
    .background(showsChrome ? Color(.systemBackground) : .black, ignoresSafeAreaEdges: .all)
    .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { showsChrome.toggle() } }
    .onChange(of: position) { shown = position }
    .navigationTitle(row?.name ?? "")
    .navigationSubtitle(row?.object?.lastModified?.formatted(date: .abbreviated, time: .shortened) ?? "")
    .navigationBarTitleDisplayMode(.inline)
    .toolbarVisibility(.hidden, for: .tabBar)
    .toolbarVisibility(showsChrome ? .visible : .hidden, for: .navigationBar, .bottomBar)
    .statusBarHidden(!showsChrome)
    .toolbar {
      ToolbarItem(placement: .bottomBar) {
        if let row, let object = row.object {
          ShareLink(
            item: RemoteFile(object: object, versionID: row.versionID, source: source, app: app),
            preview: SharePreview(row.name))
        }
      }
      ToolbarSpacer(.flexible, placement: .bottomBar)
      ToolbarItemGroup(placement: .bottomBar) {
        Button("Share as Link", systemImage: "link") { link = row }
        Button("Info", systemImage: "info.circle") { info = row }
      }
      if source.profile.allowsChanges, row?.versionID == nil {
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
          Button("Delete", systemImage: "trash", role: .destructive) { asksToDelete = true }
            .confirmationDialog(
              "Delete “\(row?.name ?? "")”?", isPresented: $asksToDelete, titleVisibility: .visible
            ) {
              Button("Delete", role: .destructive) {
                if let row { transfers.delete([row], in: target) }
                dismiss()
              }
            }
        }
      }
    }
    .sheet(item: $info) { ItemInfo(row: $0, source: source, target: target) }
    .sheet(item: $link) { ShareLinkSheet(row: $0, source: source) }
  }
}

private struct PreviewPage: View {
  private enum Content {
    case loading
    case image(UIImage)
    case player(AVPlayer)
    case pdf(PDFDocument)
    case text(String)
    case none(String)
  }

  let row: BrowserRow
  let source: AppModel.DownloadSource
  let isCurrent: Bool
  let bars: EdgeInsets
  @Environment(AppModel.self) private var app
  @State private var content = Content.loading

  private static let textLimit: Int64 = 512 * 1024
  private var type: UTType { UTType(filenameExtension: (row.fullKey as NSString).pathExtension) ?? .data }

  var body: some View {
    Group {
      switch content {
      case .loading: ProgressView().controlSize(.large)
      case .image(let image): ZoomableImage(image: image, name: row.name).ignoresSafeArea()
      case .player(let player):
        PlayerPage(player: player)
          .onChange(of: isCurrent, initial: true) { if isCurrent { player.play() } else { player.pause() } }
          .onDisappear { player.pause() }
      case .pdf(let document): PDFPage(document: document, bars: bars)
      case .text(let text):
        ScrollView {
          Text(text)
            .font(.system(.footnote, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .padding(bars)
        }
      case .none(let reason):
        VStack(spacing: 18) {
          Thumbnail(row: row, source: source, symbolSize: 44)
            .frame(width: 112, height: 112)
            .clipShape(.rect(cornerRadius: 28, style: .continuous))
          VStack(spacing: 6) {
            Text(row.name).font(.headline).multilineTextAlignment(.center)
            Text([row.kindLabel, row.sizeLabel].compactMap { $0 }.joined(separator: " · "))
              .font(.subheadline).foregroundStyle(.secondary)
            Text(reason).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
          }
        }
        .padding(32)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .task(id: row.id) { content = await load() }
  }

  private func load() async -> Content {
    guard let object = row.object else { return .none("") }
    do {
      if type.conforms(to: .audiovisualContent) {
        return try await player(object)
      }
      let isText = type.conforms(to: .text) || type.conforms(to: .json) || type.conforms(to: .xml)
      let isReadable = type.conforms(to: .image) || type.conforms(to: .pdf) || isText
      guard isReadable else { return .none("Share it to open it in another app.") }
      let limit = isText ? Self.textLimit : BrowserRow.previewLimit
      guard object.size <= limit else {
        return .none("Too big to show here. Share it to open it in another app.")
      }
      let file = try await app.downloadToPrivateTemp(
        object, versionID: row.versionID, from: source, maximumBytes: limit)
      defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
      let data = try Data(contentsOf: file)
      if type.conforms(to: .pdf) {
        return PDFDocument(data: data).map(Content.pdf) ?? .none("This PDF can’t be read.")
      }
      if isText { return .text(String(decoding: data, as: UTF8.self)) }
      let image = await Task.detached { Self.decode(data) }.value
      return image.map(Content.image) ?? .none("This picture can’t be read.")
    } catch {
      return .none(AppModel.failure(for: error).message)
    }
  }

  private func player(_ object: ObjectSummary) async throws -> Content {
    if source.profile.isDemo {
      // The samples' big videos are stand-ins without any content.
      guard object.size <= BrowserRow.previewLimit, let file = DemoRepository.bundledFile(forKey: object.key)
      else { return .none("A stand-in: the samples don’t include videos this big.") }
      return .player(AVPlayer(url: file))
    }
    let url = try await app.repository.presignedURL(
      profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: object.key,
      versionID: row.versionID, expiresIn: .seconds(6 * 3600), downloadFileName: nil)
    return .player(AVPlayer(url: url))
  }

  /// At most 4,096 pixels a side: sharp when zoomed in, without holding a 48-megapixel bitmap in memory.
  private nonisolated static func decode(_ data: Data) -> UIImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceShouldCacheImmediately: true,
          kCGImageSourceThumbnailMaxPixelSize: 4096,
        ] as CFDictionary)
    else { return nil }
    return UIImage(cgImage: image)
  }
}

/// Pinch and double-tap zoom, as in Photos.
private struct ZoomableImage: UIViewRepresentable {
  let image: UIImage
  let name: String

  final class ZoomView: UIScrollView, UIScrollViewDelegate {
    let picture = UIImageView()

    override init(frame: CGRect) {
      super.init(frame: frame)
      delegate = self
      maximumZoomScale = 6
      showsVerticalScrollIndicator = false
      showsHorizontalScrollIndicator = false
      contentInsetAdjustmentBehavior = .never
      backgroundColor = .clear
      picture.contentMode = .scaleAspectFit
      picture.isAccessibilityElement = true
      addSubview(picture)
      let tap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
      tap.numberOfTapsRequired = 2
      addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
      super.layoutSubviews()
      if zoomScale == 1 { picture.frame = bounds }
      // Only the picture itself, so VoiceOver still finds the buttons above and below it.
      if let image = picture.image {
        picture.accessibilityFrame = UIAccessibility.convertToScreenCoordinates(
          AVMakeRect(aspectRatio: image.size, insideRect: picture.bounds), in: picture)
      }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }

    @objc private func toggleZoom(_ tap: UITapGestureRecognizer) {
      guard zoomScale == 1 else { return setZoomScale(1, animated: true) }
      let point = tap.location(in: picture)
      let size = CGSize(width: bounds.width / 3, height: bounds.height / 3)
      zoom(
        to: CGRect(
          x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height),
        animated: true)
    }
  }

  func makeUIView(context: Context) -> ZoomView { ZoomView() }
  func updateUIView(_ view: ZoomView, context: Context) {
    view.picture.image = image
    view.picture.accessibilityLabel = name
    view.setNeedsLayout()
  }
}

/// `VideoPlayer` paints everything around the picture black, which turns the light bars above it grey.
private struct PlayerPage: UIViewControllerRepresentable {
  let player: AVPlayer

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.player = player
    controller.view.backgroundColor = .clear
    return controller
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}
}

private struct PDFPage: UIViewRepresentable {
  let document: PDFDocument
  let bars: EdgeInsets

  func makeUIView(context: Context) -> PDFView {
    let view = PDFView()
    view.autoScales = true
    view.backgroundColor = .clear
    view.document = document
    return view
  }

  /// PDFView has no insets of its own, and without them the first lines can't be scrolled out from under the bar.
  func updateUIView(_ view: PDFView, context: Context) {
    guard let scroll = view.subviews.lazy.compactMap({ $0 as? UIScrollView }).first else { return }
    let inset = UIEdgeInsets(top: bars.top, left: 0, bottom: bars.bottom, right: 0)
    guard scroll.contentInset != inset else { return }
    let isAtTop = scroll.contentOffset.y <= -scroll.contentInset.top
    scroll.contentInset = inset
    if isAtTop { scroll.contentOffset.y = -inset.top }
  }
}
