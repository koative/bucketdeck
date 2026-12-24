import BucketdeckCore
import Foundation
import Testing

@testable import BucketdeckMobile

@MainActor
struct FolderModelTests {
  @Test func aFolderShowsItsFoldersThenItsFilesInTheChosenOrder() async throws {
    let samples = try await Samples()
    try await samples.put("12345", "t/a10.txt")
    try await samples.put("1", "t/a2.txt")
    try await samples.put("123", "t/deep/inside.txt")
    // How S3 keeps an empty folder: a file with the folder's own name, which nobody wants to see.
    try await samples.put("", "t/")
    let folder = try await samples.folder("t/")
    #expect(folder.problem == nil && !folder.isLoadingFirstPage)
    #expect(folder.rows(sort: .name).folders.map(\.name) == ["deep"])
    #expect(folder.rows(sort: .name).files.map(\.name) == ["a2.txt", "a10.txt"])
    #expect(folder.rows(sort: .size).files.map(\.name) == ["a10.txt", "a2.txt"])
    #expect(folder.rows(sort: .date).files.map(\.name) == ["a2.txt", "a10.txt"])
  }

  @Test func lookingBackShowsTheFolderAsItWasAndChangesNothing() async throws {
    let samples = try await Samples()
    try await samples.put("one", "t/a.txt")
    try await Task.sleep(for: .milliseconds(20))
    try await samples.put("second", "t/a.txt")
    try await samples.put("new", "t/b.txt")
    let folder = try await samples.folder("t/")
    #expect(folder.allowsChanges)
    folder.startTimeTravel()
    try await waitUntil { folder.history?.isRunning == false }
    #expect(!folder.allowsChanges)
    let first: Date = try #require(folder.moments.first)
    folder.moment = first
    let past = folder.rows(sort: .name).files
    #expect(past.map(\.name) == ["a.txt"])
    #expect(past.first?.object?.size == 3 && past.first?.versionID != nil)
    folder.endTimeTravel()
    #expect(folder.rows(sort: .name).files.map(\.name) == ["a.txt", "b.txt"])
    #expect(folder.allowsChanges)
  }

  @Test func aFolderThatCantBeOpenedSaysWhy() async throws {
    let samples = try await Samples()
    let gone = FolderModel(
      target: InsightTarget(
        profileID: DemoRepository.studio.id, location: try S3Location(bucket: "no-such-bucket", prefix: "")),
      app: samples.app)
    await gone.load()
    #expect(gone.problem != nil && !gone.isLoadingFirstPage)
  }
}
