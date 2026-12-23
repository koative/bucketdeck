import AppIntents
import BucketdeckCore
import Foundation

struct IntentFailure: Error, CustomLocalizedStringResourceConvertible {
  let localizedStringResource: LocalizedStringResource
  init(_ message: String) { localizedStringResource = "\(message)" }
}

/// Also what Spotlight runs when a pinned folder is chosen there.
struct OpenFavoriteIntent: OpenIntent {
  static let title: LocalizedStringResource = "Open Pinned Folder"
  static let description = IntentDescription("Opens a folder you pinned in Bucketdeck.")
  static let supportedModes: IntentModes = .foreground(.immediate)

  @Parameter(title: "Folder") var target: FavoriteEntity
  @Dependency private var library: Library

  @MainActor func perform() async throws -> some IntentResult {
    library.requested = InsightTarget(profileID: target.profileID, location: target.location)
    return .result()
  }
}

/// Lets an automation send every new scan, screenshot or recording to a bucket.
struct UploadFilesIntent: AppIntent {
  static let title: LocalizedStringResource = "Upload Files"
  static let description = IntentDescription(
    "Uploads files to a folder you pinned in Bucketdeck and gives you links to them.")
  /// The keys can't be read while the device is locked, and nobody else should be able to upload then.
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
  static let supportedModes: IntentModes = .background

  @Parameter(title: "Files") var files: [IntentFile]
  @Parameter(title: "Folder") var folder: FavoriteEntity
  @Parameter(title: "Links Work For", default: .day) var expiry: ShareLinkExpiry
  @Dependency private var library: Library

  static var parameterSummary: some ParameterSummary {
    Summary("Upload \(\.$files) to \(\.$folder)") { \.$expiry }
  }

  @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[URL]> {
    let app = library.app
    await app.loadProfilesIfNeeded()
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    do {
      let source = try await app.downloadSource(
        for: InsightTarget(profileID: folder.profileID, location: folder.location))
      guard source.profile.allowsChanges else {
        throw IntentFailure("“\(source.profile.name)” is read-only. Turn on Allow Changes in its settings.")
      }
      // Shortcuts hands over data rather than paths; the name comes from another app, so only its last part counts.
      let urls = try files.enumerated().map { index, file in
        let folder = directory.appending(path: "\(index)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: PreviewFileName.from(objectKey: file.filename))
        // A long recording needn't fit into memory.
        if let original = file.fileURL {
          let isScoped = original.startAccessingSecurityScopedResource()
          defer { if isScoped { original.stopAccessingSecurityScopedResource() } }
          try FileManager.default.copyItem(at: original, to: url)
        } else {
          try file.data.write(to: url)
        }
        return url
      }
      let changes = ObjectChanges(repository: app.repository, source: source)
      let plan =
        try await changes.uploadPlan(urls, into: folder.location.prefix) { _, _ in (.keepBoth, true) } ?? []
      let result = await changes.upload(plan) { _ in }
      guard result.failedKeys.isEmpty else {
        throw IntentFailure("\(countLabel(result.failedKeys.count, "file")) couldn’t be uploaded.")
      }
      guard let life = expiry.lifetime(signedWith: source.credentials) else { return .result(value: []) }
      var links: [URL] = []
      for item in plan {
        links.append(
          try await app.repository.presignedURL(
            profile: source.profile, credentials: source.credentials, bucket: source.bucket, key: item.key,
            versionID: nil, expiresIn: .seconds(life.seconds), downloadFileName: nil))
      }
      return .result(value: links)
    } catch let failure as IntentFailure {
      throw failure
    } catch {
      throw IntentFailure(AppModel.failure(for: error).message)
    }
  }
}

struct BucketdeckShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: UploadFilesIntent(),
      phrases: ["Upload files with \(.applicationName)", "Upload to \(.applicationName)"],
      shortTitle: "Upload Files", systemImageName: "arrow.up.doc")
    AppShortcut(
      intent: OpenFavoriteIntent(),
      phrases: ["Open \(\.$target) in \(.applicationName)"],
      shortTitle: "Open Pinned Folder", systemImageName: "pin")
  }
}
