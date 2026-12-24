import BucketdeckCore
import Foundation
import Testing
import UIKit

@testable import BucketdeckMobile

/// Serialized: the question about a taken name is asked over the app's one window.
@MainActor @Suite(.serialized)
struct TransferCenterTests {
  /// Starts one job, waits until it ended, and hands it back.
  private func finish(
    _ transfers: TransferCenter, _ start: () -> Void
  ) async throws -> TransferCenter.Job {
    let before = transfers.changes
    start()
    try await waitUntil { transfers.changes == before + 1 }
    return try #require(transfers.jobs.first)
  }

  @Test func anUploadLandsInItsFolderAndOnlyTheAppsOwnCopyIsRemoved() async throws {
    let samples = try await Samples()
    let transfers = TransferCenter(app: samples.app)
    let copy = try Samples.file("hello", named: "a.txt")
    let job = try await finish(transfers) { transfers.upload([copy], into: try! samples.target("t/")) }
    #expect(job.state == .done && job.done == 1 && job.shared?.key == "t/a.txt")
    #expect(try await samples.text("t/a.txt") == "hello")
    #expect(!FileManager.default.fileExists(atPath: copy.path))

    let theirs = URL.documentsDirectory.appending(path: "MobileTests-\(UUID()).txt")
    try Data("mine".utf8).write(to: theirs)
    defer { try? FileManager.default.removeItem(at: theirs) }
    #expect(
      try await finish(transfers) { transfers.upload([theirs], into: try! samples.target("t/")) }.state
        == .done)
    #expect(FileManager.default.fileExists(atPath: theirs.path))
  }

  @Test func aReadOnlyConnectionRefusesEveryChange() async throws {
    let samples = try await Samples(allowsChanges: false)
    let transfers = TransferCenter(app: samples.app)
    let target = try samples.target("t/")
    try await samples.put("one", "t/a.txt")
    let row = try await samples.row("a.txt", in: "t/")
    let file = try Samples.file("two", named: "b.txt")
    let changes: [() -> Void] = [
      { transfers.upload([file], into: target) },
      { transfers.delete([row], in: target) },
      { transfers.move([row], in: target, to: "elsewhere/") },
      { transfers.rename(row, to: "c.txt", in: target) },
      { transfers.createFolder("new", in: target) },
    ]
    for change in changes {
      guard case .failed(let reason) = try await finish(transfers, change).state else {
        Issue.record("a change went through")
        continue
      }
      #expect(reason.contains("read-only"))
    }
    #expect(try await samples.keys("t/") == ["t/a.txt"])
    #expect(try await samples.keys("elsewhere/").isEmpty)
  }

  @Test func renamingAndNewFoldersNeverReplaceWhatIsThere() async throws {
    let samples = try await Samples()
    let transfers = TransferCenter(app: samples.app)
    let target = try samples.target("t/")
    try await samples.put("one", "t/a.txt")
    try await samples.put("two", "t/b.txt")
    try await samples.put("three", "t/deep/c.txt")
    let row = try await samples.row("a.txt", in: "t/")
    let taken = try await finish(transfers) { transfers.rename(row, to: "b.txt", in: target) }
    let folder = try await finish(transfers) { transfers.createFolder("deep", in: target) }
    for job in [taken, folder] {
      guard case .failed(let reason) = job.state else {
        Issue.record("“\(job.title)” went through")
        continue
      }
      #expect(reason.contains("already exists"))
    }
    #expect(try await samples.text("t/a.txt") == "one")
    #expect(try await samples.text("t/b.txt") == "two")
    #expect(try await finish(transfers) { transfers.rename(row, to: "d.txt", in: target) }.state == .done)
    #expect(try await samples.keys("t/") == ["t/b.txt", "t/d.txt", "t/deep/c.txt"])
  }

  @Test func aFolderMovesWithEverythingInItButNotIntoItself() async throws {
    let samples = try await Samples()
    let transfers = TransferCenter(app: samples.app)
    let target = try samples.target("t/")
    try await samples.put("one", "t/deep/a.txt")
    try await samples.put("two", "t/deep/er/b.txt")
    let row = try await samples.row("deep", in: "t/")
    guard
      case .failed = try await finish(
        transfers, { transfers.move([row], in: target, to: "t/deep/er/") }
      ).state
    else {
      Issue.record("a folder moved into itself")
      return
    }
    #expect(try await samples.keys("t/") == ["t/deep/a.txt", "t/deep/er/b.txt"])
    #expect(try await finish(transfers) { transfers.move([row], in: target, to: "u/") }.state == .done)
    #expect(try await samples.keys("t/").isEmpty)
    #expect(try await samples.keys("u/") == ["u/deep/a.txt", "u/deep/er/b.txt"])
  }

  @Test func aDeletedFileComesBackFromItsVersion() async throws {
    let samples = try await Samples()
    let transfers = TransferCenter(app: samples.app)
    let target = try samples.target("t/")
    try await samples.put("one", "t/a.txt")
    let row = try await samples.row("a.txt", in: "t/")
    #expect(try await finish(transfers) { transfers.delete([row], in: target) }.state == .done)
    #expect(try await samples.keys("t/").isEmpty)
    let folder = try await samples.folder("t/")
    folder.startTimeTravel()
    try await waitUntil { folder.history?.isRunning == false }
    let version = try #require(folder.history?.versions.first { !$0.isDeleteMarker })
    #expect(try await finish(transfers) { transfers.restore(version, in: target) }.state == .done)
    #expect(try await samples.text("t/a.txt") == "one")
  }

  @Test func aTakenNameIsAskedAboutAndStoppingLeavesTheFileAlone() async throws {
    let samples = try await Samples()
    let transfers = TransferCenter(app: samples.app)
    try await samples.put("original", "t/a.txt")
    let file = try Samples.file("replacement", named: "a.txt")
    var question: UIAlertController? {
      let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      var top = scenes.first?.windows.first { $0.windowLevel == .normal }?.rootViewController
      while let next = top?.presentedViewController { top = next }
      return top as? UIAlertController
    }
    var stopping: Task<Void, any Error>?
    let job = try await finish(transfers) {
      transfers.upload([file], into: try! samples.target("t/"))
      stopping = Task {
        try await waitUntil { question != nil }
        #expect(question?.title == "“a.txt” already exists")
        transfers.cancel(transfers.jobs[0].id)
      }
    }
    try await stopping?.value
    #expect(job.state == .cancelled && job.done == 0)
    #expect(try await samples.text("t/a.txt") == "original")
    try await waitUntil { question == nil }
  }
}
