import BucketdeckCore
import Foundation
import Testing

@testable import BucketdeckMobile

@MainActor
struct LibraryTests {
  @Test func bucketsAreListedMeasuredAndRememberedUntilTheConnectionGoes() async throws {
    let samples = try await Samples()
    let defaults = scratchDefaults()
    let library = Library(app: samples.app, defaults: defaults)
    await library.start()
    let studio = try #require(samples.app.profile(DemoRepository.studio.id))
    #expect(library.names(studio) == ["kestrel-platform", "kestrel-studio"])
    let measured = try #require(library.facts("kestrel-studio", in: studio.id))
    #expect(measured.bytes > 0 && measured.objectCount > 0 && measured.price != nil)
    #expect(Library(app: samples.app, defaults: defaults).facts("kestrel-studio", in: studio.id) == measured)
    try await library.remove(studio)
    #expect(library.names(studio).isEmpty)
    #expect(Library(app: samples.app, defaults: defaults).facts.isEmpty)
  }

  @Test func placesAreTheBucketsAndThenThePinnedFolders() async throws {
    let samples = try await Samples()
    let library = Library(app: samples.app, defaults: scratchDefaults())
    var profile = DemoRepository.studio
    profile.knownBucket = "kestrel-studio"
    profile.startingPrefix = "campaigns/"
    profile.favorites = try ["campaigns/", "footage/"].map {
      try S3Location(bucket: "kestrel-studio", prefix: $0)
    }
    await library.refresh(profile)
    // The bucket opens at the starting folder, so the same folder isn't offered again as a pinned one.
    #expect(library.places(profile).map(\.location.prefix) == ["campaigns/", "footage/"])
    #expect(library.home("another", in: profile)?.location.prefix == "")
  }
}
