import BucketdeckCore
import SwiftUI

/// Everything the service knows about one file, and its earlier versions.
struct ItemInfo: View {
  let row: BrowserRow
  let source: AppModel.DownloadSource
  let target: InsightTarget

  @Environment(AppModel.self) private var app
  @Environment(TransferCenter.self) private var transfers
  @Environment(\.dismiss) private var dismiss
  @State private var details: ObjectDetails?
  @State private var picture: ImageMetadata.Info?
  @State private var history: ObjectHistory?
  @State private var failure: S3Failure?
  @State private var restoring: ObjectVersion?

  var body: some View {
    NavigationStack {
      List {
        Section {
          HStack(spacing: 16) {
            Thumbnail(row: row, source: source)
              .frame(width: 68, height: 68)
              .clipShape(.rect(cornerRadius: 17, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
              Text(row.name).font(.headline).lineLimit(3)
              Text([row.kindLabel, row.sizeLabel].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(.secondary)
            }
          }
          .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
        }
        .listRowBackground(Color.clear)
        if let failure {
          Section { ProblemView(failure: failure).listRowInsets(EdgeInsets()) }
        }
        Section {
          fact(
            "Modified",
            (details?.lastModified ?? row.object?.lastModified)?.formatted(date: .long, time: .shortened))
          fact(
            "Storage class",
            StorageClassName.display(details?.storageClass ?? row.object?.storageClass ?? "STANDARD"))
          fact("Costs about", monthlyCost)
          fact("Type", details?.contentType)
          fact("Encryption", details?.serverSideEncryption.map(StorageClassName.encryption))
        }
        if let picture {
          Section("Picture") {
            fact("Size", dimensions(picture))
            fact("Taken", picture.dateTaken?.formatted(date: .long, time: .shortened))
            fact("Camera", [picture.make, picture.model].compactMap { $0 }.joined(separator: " "))
            fact("Lens", picture.lens)
            fact("Exposure", picture.exposure)
          }
        }
        if let versions = history?.versions, versions.count > 1 {
          Section("Versions") { ForEach(versions) { version($0) } }
        }
        pairs("Tags", details?.tags)
        pairs("Metadata", details?.metadata)
        Section("Copy") {
          copy("S3 address", "s3://\(source.bucket)/\(row.fullKey)")
          copy("ARN", "arn:aws:s3:::\(source.bucket)/\(row.fullKey)")
          if let eTag = details?.eTag ?? row.object?.eTag { copy("ETag", eTag) }
        }
      }
      .contentMargins(.top, 8, for: .scrollContent)
      .navigationTitle("Info")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
      }
    }
    .presentationDetents([.medium, .large])
    .task { await load() }
    .alert(
      "Bring back the version from \(restoring?.lastModified?.formatted(date: .abbreviated, time: .shortened) ?? "then")?",
      isPresented: Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } }),
      presenting: restoring
    ) { version in
      Button("Restore") {
        transfers.restore(version, in: target)
        dismiss()
      }
      Button("Cancel", role: .cancel) {}
    } message: { _ in
      Text("It becomes the current file. The versions since then are kept.")
    }
  }

  private func load() async {
    let history = ObjectHistory(repository: app.repository, source: source, key: row.fullKey)
    self.history = history
    history.start()
    do {
      details = try await app.repository.objectDetails(
        profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: row.fullKey,
        versionID: row.versionID)
    } catch {
      if !Task.isCancelled { failure = AppModel.failure(for: error) }
    }
    if row.symbol == "photo", row.versionID == nil {
      let data = try? await app.repository.readObjectBytes(
        profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: row.fullKey,
        range: 0..<ImageMetadata.prefixLength)
      if let data { picture = await Task.detached { ImageMetadata.read(data).info }.value }
    }
  }

  private var monthlyCost: String? {
    guard let object = row.object, let pricing = source.profile.pricing else { return nil }
    let cost = pricing.monthlyCost(
      size: object.size, storageClass: details?.storageClass ?? object.storageClass ?? "STANDARD")
    return "\(money(cost, pricing.currencyCode)) a month"
  }

  private func dimensions(_ info: ImageMetadata.Info) -> String? {
    guard let width = info.pixelWidth, let height = info.pixelHeight else { return nil }
    return "\(width) × \(height)"
  }

  @ViewBuilder private func fact(_ name: String, _ value: String?) -> some View {
    if let value, !value.isEmpty { LabeledContent(name, value: value) }
  }

  @ViewBuilder private func pairs(_ title: String, _ values: [String: String]?) -> some View {
    if let values, !values.isEmpty {
      Section(title) {
        ForEach(values.sorted { $0.key < $1.key }, id: \.key) { LabeledContent($0.key, value: $0.value) }
      }
    }
  }

  private func copy(_ name: String, _ value: String) -> some View {
    Button {
      UIPasteboard.general.string = value
    } label: {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(name).foregroundStyle(.primary)
          Text(value).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(
            .middle)
        }
        Spacer()
        Image(systemName: "doc.on.doc").foregroundStyle(.tint)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityHint("Copies it")
  }

  private func version(_ version: ObjectVersion) -> some View {
    HStack(spacing: 14) {
      Image(
        systemName: version.isDeleteMarker ? "trash" : version.isLatest ? "checkmark.circle.fill" : "clock"
      )
      .foregroundStyle(
        version.isLatest && !version.isDeleteMarker ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)
      )
      .frame(width: 24)
      VStack(alignment: .leading, spacing: 2) {
        Text(version.lastModified?.formatted(date: .abbreviated, time: .shortened) ?? "Unknown date")
        Text(
          version.isDeleteMarker
            ? "Deleted"
            : version.size.formatted(.byteCount(style: .file)) + (version.isLatest ? " · Current" : "")
        )
        .font(.subheadline).foregroundStyle(.secondary)
      }
      Spacer()
      if source.profile.allowsChanges, !version.isLatest, !version.isDeleteMarker {
        Button("Restore") { restoring = version }.buttonStyle(.bordered).buttonBorderShape(.capsule)
          .controlSize(.small)
      }
    }
  }
}
