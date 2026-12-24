import AppKit
import BucketdeckCore
import Foundation
import Testing

@testable import Bucketdeck

// MARK: - Samples

@MainActor
@Test func samplesNeverReachTheLiveAdapterAndRealConnectionsNeverReachTheSamples() async throws {
  let live = StubRepository(buckets: ["mine"])
  let model = try await sampleModel(live: live)
  try await waitUntil { model.buckets == ["kestrel-platform", "kestrel-studio"] }
  #expect(await live.resolvedProfiles.isEmpty)
  let real = try garageProfile()
  #expect(
    try await model.repository.listBuckets(profile: real, credentials: testCredentials) == ["mine"])
  // Opening them again adds no copies.
  try await model.openSamples()
  #expect(model.profiles.count == 2)
}

@Test func sampleStorageKeepsVersionsAndUndeletes() async throws {
  let demo = DemoRepository(assets: [])
  let studio = source(DemoRepository.studio, "kestrel-studio")
  try await put("one", "notes/a.txt", demo, studio)
  try await put("two", "notes/a.txt", demo, studio)
  #expect(
    try await demo.deleteObjects(
      profile: studio.profile, credentials: studio.credentials, bucket: studio.bucket, keys: ["notes/a.txt"]
    ).isEmpty)
  #expect(try await keys(demo, studio, "notes/").isEmpty)
  let versions = try await demo.listObjectVersions(
    profile: studio.profile, credentials: studio.credentials, bucket: studio.bucket, prefix: "notes/",
    delimiter: nil, keyMarker: nil, versionIDMarker: nil
  ).versions
  #expect(versions.map(\.isDeleteMarker) == [true, false, false])
  try await demo.copyObject(
    profile: studio.profile, credentials: studio.credentials, bucket: studio.bucket, sourceKey: "notes/a.txt",
    sourceVersionID: versions[2].versionID, destinationKey: "notes/a.txt", headers: nil)
  let restored = try await demo.readObjectBytes(
    profile: studio.profile, credentials: studio.credentials, bucket: studio.bucket, key: "notes/a.txt",
    range: 0..<100)
  #expect(String(decoding: restored, as: UTF8.self) == "one")
}

@Test func customPricesReplaceTheListPrice() throws {
  let defaults = scratchDefaults()
  let id = UUID()
  #expect(CustomPrice.load(for: id, from: defaults) == nil)
  let price = CustomPrice(perGB: 0.004, currencyCode: "EUR")
  CustomPrice.save(price, for: id, to: defaults)
  #expect(CustomPrice.load(for: id, from: defaults) == price)
  CustomPrice.save(nil, for: id, to: defaults)
  #expect(CustomPrice.load(for: id, from: defaults) == nil)
  #expect(money(0.004, "USD").hasPrefix("less than"))
  #expect(!money(0, "USD").hasPrefix("less than"))
}

// MARK: - Shell

@Test func paletteRanksPrefixesThenWordsThenScatteredLetters() throws {
  let score = { CommandPalette.score($0, query: $1) }
  let prefix = try #require(score("Storage Overview", "sto"))
  let word = try #require(score("kestrel-storage", "sto"))
  let inside = try #require(score("Bistro", "stro"))
  let scattered = try #require(score("Storage Overview", "sgov"))
  #expect(prefix > word && word > inside && inside > scattered)
  #expect(score("Résumés", "resume") != nil)
  #expect(score("Upload", "xyz") == nil)
}

@MainActor
@Test func creatingABucketLeavesOnesYouOwnAlone() async throws {
  let repository = StubRepository(buckets: ["mine"])
  let (model, _) = try await stubModel(repository)
  #expect(await model.createBucket(named: "mine", versioning: true)?.contains("already have") == true)
  #expect(await repository.createdBuckets.isEmpty)
  #expect(await repository.versionedBuckets.isEmpty)
  #expect(await model.createBucket(named: "fresh", versioning: true) == nil)
  #expect(await repository.createdBuckets == ["fresh"])
  #expect(await repository.versionedBuckets == ["fresh"])
}

@MainActor
@Test func theAppStaysOpenAndAsksWhileFilesAreCopied() {
  let delegate = AppDelegate()
  var asked = 0
  var isWorking = true
  delegate.keepsRunning = { false }
  delegate.isWorking = { isWorking }
  delegate.confirmQuit = {
    asked += 1
    return asked > 1
  }
  #expect(!delegate.applicationShouldTerminateAfterLastWindowClosed(NSApp))
  #expect(delegate.applicationShouldTerminate(NSApp) == .terminateCancel)
  #expect(delegate.applicationShouldTerminate(NSApp) == .terminateNow)
  isWorking = false
  #expect(delegate.applicationShouldTerminateAfterLastWindowClosed(NSApp))
  #expect(delegate.applicationShouldTerminate(NSApp) == .terminateNow)
  #expect(asked == 2)
}

@MainActor
@Test func bucketNamesFollowS3Rules() {
  for name in ["abc", "my-bucket.2026", String(repeating: "a", count: 63)] {
    #expect(AppModel.bucketNameProblem(name) == nil, "\(name)")
  }
  for name in [
    "ab", "My-bucket", "a_b_c", "-abc", "abc-", ".abc", "a..b", "çok", String(repeating: "a", count: 64),
  ] {
    #expect(AppModel.bucketNameProblem(name) != nil, "\(name)")
  }
}

@Test func typedFoldersGetTheirSlash() {
  #expect(S3Location(folder: " s3://b/a/c ")?.displayString == "s3://b/a/c/")
  #expect(S3Location(folder: "s3://b")?.prefix == "")
  #expect(S3Location(folder: "nonsense") == nil)
}

/// The page reads the name after the #; anywhere else in the address it would be sent to a server.
@Test func sampleLinksOpenThePageAboutLinks() async throws {
  let link = await DemoRepository(assets: []).presignedURL(
    profile: DemoRepository.studio, credentials: DemoRepository.credentials, bucket: "kestrel-studio",
    key: "campaigns/yaz #1 & 50% ışık.jpg", versionID: nil, expiresIn: .seconds(3600), downloadFileName: nil)
  let parts = try #require(URLComponents(url: link, resolvingAgainstBaseURL: false))
  #expect(parts.host == "bucketdeck.com" && parts.path == "/sample-link/" && parts.query == nil)
  #expect(parts.fragment == "yaz #1 & 50% ışık.jpg")
}

/// A release without these could never be updated from inside the app.
@Test func theAppCanBeUpdated() {
  let info = Bundle.main.infoDictionary ?? [:]
  #expect((info["SUFeedURL"] as? String)?.hasPrefix("https://") == true)
  #expect((info["SUPublicEDKey"] as? String).flatMap { Data(base64Encoded: $0) }?.count == 32)
  #expect(info["SURequireSignedFeed"] as? Bool == true)
  #expect(info["SUVerifyUpdateBeforeExtraction"] as? Bool == true)
}
