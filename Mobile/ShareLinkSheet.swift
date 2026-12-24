import BucketdeckCore
import CoreImage.CIFilterBuiltins
import SwiftUI

/// A link that opens one file for anyone, until it expires.
struct ShareLinkSheet: View {
  let row: BrowserRow
  let source: AppModel.DownloadSource

  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @AppStorage("shareLinkExpiry") private var expiry = ShareLinkExpiry.day
  @State private var link: URL?
  @State private var code: UIImage?
  @State private var expires: Date?
  @State private var note: String?
  @State private var isCopied = false

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 24) {
          ZStack {
            BucketCover(source.bucket)
            Group {
              if let code {
                Image(uiImage: code).interpolation(.none).resizable().scaledToFit()
                  .accessibilityLabel("QR code of the link")
              } else if note == nil {
                ProgressView().tint(.gray)
              } else {
                Image(systemName: "link").font(.largeTitle).foregroundStyle(.gray)
              }
            }
            .frame(width: 168, height: 168)
            .padding(16)
            .background(.white, in: .rect(cornerRadius: 24, style: .continuous))
          }
          .frame(height: 248)
          .clipShape(.rect(cornerRadius: 30, style: .continuous))
          VStack(spacing: 5) {
            Text(row.name).font(.headline).lineLimit(1).truncationMode(.middle)
            Text(
              note
                ?? "Anyone with the link can open this file until \(expires?.formatted(date: .abbreviated, time: .shortened) ?? "it expires")."
            )
            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
          }
          Picker("Works for", selection: $expiry) {
            Text("15 min").tag(ShareLinkExpiry.fifteenMinutes)
            Text("1 hour").tag(ShareLinkExpiry.hour)
            Text("1 day").tag(ShareLinkExpiry.day)
            Text("7 days").tag(ShareLinkExpiry.week)
          }
          .pickerStyle(.segmented)
          GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
              Button {
                UIPasteboard.general.url = link
                withAnimation(.snappy) { isCopied = true }
              } label: {
                Label(isCopied ? "Copied" : "Copy Link", systemImage: isCopied ? "checkmark" : "doc.on.doc")
                  .contentTransition(.symbolEffect(.replace))
                  .frame(maxWidth: .infinity)
              }
              .buttonStyle(.glassProminent)
              if let link {
                ShareLink(item: link) {
                  Label("Send", systemImage: "square.and.arrow.up").labelStyle(.iconOnly)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
              }
            }
          }
          .controlSize(.extraLarge)
          .disabled(link == nil)
        }
        .padding(.horizontal, 20)
      }
      .scrollBounceBehavior(.basedOnSize)
      .navigationTitle("Share as Link")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
      }
    }
    .presentationDetents([.fraction(0.78), .large])
    .sensoryFeedback(.success, trigger: isCopied) { _, copied in copied }
    .task(id: expiry) { await sign() }
  }

  private func sign() async {
    isCopied = false
    guard let life = expiry.lifetime(signedWith: source.credentials) else {
      note = "These credentials are about to expire, so a link wouldn’t last."
      return
    }
    do {
      let url = try await app.repository.presignedURL(
        profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: row.fullKey,
        versionID: row.versionID, expiresIn: .seconds(life.seconds), downloadFileName: nil)
      link = url
      expires = .now + life.seconds
      note =
        source.profile.isDemo
        ? "A sample file. Its link opens a page that shows what a link to your own file does." : life.warning
      code = await Task.detached { Self.code(url.absoluteString) }.value
    } catch {
      link = nil
      code = nil
      note = AppModel.failure(for: error).message
    }
  }

  private nonisolated static func code(_ text: String) -> UIImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(text.utf8)
    filter.correctionLevel = "L"
    guard let output = filter.outputImage,
      let image = CIContext().createCGImage(output, from: output.extent)
    else { return nil }
    return UIImage(cgImage: image)
  }
}
