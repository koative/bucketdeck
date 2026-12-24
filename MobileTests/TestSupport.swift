import BucketdeckCore
import Foundation
import Testing

@testable import BucketdeckMobile

/// The samples resolve their own credentials, so nothing should ever be asked for here.
private struct NoCredentials: CredentialStore {
  struct Unexpected: Error {}
  func save(_ credentials: S3Credentials, reference: UUID) throws { throw Unexpected() }
  func load(reference: UUID) throws -> S3Credentials { throw Unexpected() }
  func delete(reference: UUID) {}
}

func scratchDefaults() -> UserDefaults { UserDefaults(suiteName: "MobileTests-\(UUID())")! }

/// The app on its sample files, in memory and apart from what the installed app keeps.
@MainActor
struct Samples {
  static let bucket = "kestrel-studio"
  let app: AppModel
  let demo = DemoRepository()
  private var profile: ConnectionProfile { app.profile(DemoRepository.studio.id) ?? DemoRepository.studio }

  init(allowsChanges: Bool = true) async throws {
    app = AppModel(
      repository: demo,
      profileStore: ProfileStore(
        fileURL: URL.temporaryDirectory.appending(path: "MobileTests-\(UUID())/profiles.json")),
      credentialStore: NoCredentials(), defaults: scratchDefaults())
    await app.loadProfilesIfNeeded()
    try await app.openSamples()
    if !allowsChanges {
      var readOnly = DemoRepository.studio
      readOnly.allowsChanges = false
      try await app.save(readOnly, credentials: nil)
    }
  }

  func target(_ prefix: String) throws -> InsightTarget {
    InsightTarget(
      profileID: DemoRepository.studio.id, location: try S3Location(bucket: Self.bucket, prefix: prefix))
  }

  func put(_ text: String, _ key: String) async throws {
    let file = try Self.file(text, named: "put.txt")
    try await demo.uploadFile(
      profile: profile, credentials: DemoRepository.credentials, bucket: Self.bucket, key: key, from: file,
      headers: ObjectHeaders()
    ) { _ in }
  }

  func text(_ key: String) async throws -> String {
    String(
      decoding: try await demo.readObjectBytes(
        profile: profile, credentials: DemoRepository.credentials, bucket: Self.bucket, key: key,
        range: 0..<1_000), as: UTF8.self)
  }

  func keys(_ prefix: String) async throws -> [String] {
    try await demo.listAllObjects(
      profile: profile, credentials: DemoRepository.credentials, bucket: Self.bucket, prefix: prefix,
      continuationToken: nil
    ).objects.map(\.key)
  }

  func folder(_ prefix: String) async throws -> FolderModel {
    let folder = FolderModel(target: try target(prefix), app: app)
    await folder.load()
    return folder
  }

  func row(_ name: String, in prefix: String) async throws -> BrowserRow {
    let rows = try await folder(prefix).rows(sort: .name)
    return try #require((rows.folders + rows.files).first { $0.name == name })
  }

  /// A file in a temporary folder of its own.
  static func file(_ text: String, named name: String) throws -> URL {
    let folder = URL.temporaryDirectory.appending(path: "MobileTests-\(UUID())")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appending(path: name)
    try Data(text.utf8).write(to: file)
    return file
  }
}

@MainActor
func waitUntil(_ condition: @MainActor () -> Bool) async throws {
  let end = ContinuousClock.now + .seconds(20)
  while !condition() {
    try #require(ContinuousClock.now < end, "Timed out")
    try await Task.sleep(for: .milliseconds(10))
  }
}
