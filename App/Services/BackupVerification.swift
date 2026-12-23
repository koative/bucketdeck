import BucketdeckCore
import BucketdeckS3
import CryptoKit
import Foundation
import Observation

/// Compares a local folder with an S3 folder by path, size and MD5-based ETag; the comparison changes neither side.
@MainActor @Observable
final class BackupVerification {
  enum Status: String, Sendable {
    case identical
    /// Same size, but the file doesn't give the ETag Bucketdeck's own upload would have (or the ETag isn't an MD5,
    /// e.g. SSE-KMS).
    case different
    case sizeMismatch
    case missingInS3
    case onlyInS3
    /// Same size, but the ETag can't prove the content (unknown multipart part size or no ETag).
    case unverified
    /// The local file couldn't be read (permissions, deleted mid-run, offline cloud file); not compared. For a
    /// folder that couldn't be opened, its path ends in "/" and so do the objects known to belong in it.
    case unreadable
  }

  struct Entry: Identifiable, Sendable {
    /// NFC-normalised path relative to both folders, "/"-separated.
    let relativePath: String
    let status: Status
    let localSize: Int64?
    let remoteSize: Int64?
    /// The object's exact key; nil when the file is only on this Mac.
    let remoteKey: String?
    /// The local file changed after the object was stored, or too shortly before to tell.
    var isNewerHere = false
    var id: String { relativePath }

    /// Something on this Mac that couldn't be read, rather than an object whose folder couldn't.
    var isUnreadableHere: Bool { status == .unreadable && (localSize != nil || remoteKey == nil) }
  }

  let location: S3Location
  let localFolder: URL
  private(set) var entries: [Entry] = []
  private(set) var checkedFiles = 0
  private(set) var totalFiles = 0
  private(set) var isRunning = false
  private(set) var failure: S3Failure?

  @ObservationIgnored private let repository: any S3Repository
  @ObservationIgnored private let source: AppModel.DownloadSource
  @ObservationIgnored private let trustsDates: Bool
  /// Internal so tests can await a run deterministically.
  @ObservationIgnored private(set) var task: Task<Void, Never>?

  /// With `trustsDates`, a file of the right size last changed before it was uploaded counts as identical without
  /// being read. Repeated backups need that; it misses a file swapped for an older one of the same size.
  init(
    repository: any S3Repository,
    source: AppModel.DownloadSource,
    location: S3Location,
    localFolder: URL,
    trustsDates: Bool = false
  ) {
    self.trustsDates = trustsDates
    self.repository = repository
    self.source = source
    self.location = location
    self.localFolder = localFolder
  }

  /// Restarts the comparison from scratch.
  func start() {
    cancel()
    entries = []
    checkedFiles = 0
    totalFiles = 0
    failure = nil
    isRunning = true
    task = Task {
      do {
        let (local, unreadable) = try await Self.localFiles(in: localFolder)
        var remote: [String: ObjectSummary] = [:]
        try await source.forEachObjectPage(repository, prefix: location.prefix) { page in
          for object in page.objects {
            guard let path = relativeKey(object.key, under: location.prefix), !path.isEmpty,
              path.unicodeScalars.last != "/", !Self.isFinderJunk(path)
            else { continue }
            remote[path.precomposedStringWithCanonicalMapping] = object
          }
          return true
        }
        let paths = Set(local.keys).union(remote.keys).sorted {
          $0.localizedStandardCompare($1) == .orderedAscending
        }
        totalFiles = paths.count + unreadable.count
        for path in unreadable {
          entries.append(
            Entry(relativePath: path, status: .unreadable, localSize: nil, remoteSize: nil, remoteKey: nil))
          checkedFiles += 1
        }
        for path in paths {
          let file = local[path]
          let object = remote[path]
          let status: Status
          // A minute of doubt: the file may have been saved while its last bytes were on the way, and the clocks
          // of this Mac and the server differ a little.
          var isNewerHere = false
          if let file, let stored = object?.lastModified {
            isNewerHere = file.modified.addingTimeInterval(60) >= stored
          }
          switch (file, object) {
          case (nil, _):
            status = unreadable.contains { path.utf8.starts(with: $0.utf8) } ? .unreadable : .onlyInS3
          case (_, nil): status = .missingInS3
          case (let file?, let object?) where file.size != object.size: status = .sizeMismatch
          case (_, let object?) where trustsDates && !isNewerHere && object.lastModified != nil:
            status = .identical
          case (let file?, let object?):
            do {
              var matches: Bool?
              if let eTag = object.eTag {
                matches = try await Self.matches(file.url, size: file.size, eTag: eTag)
              }
              status = matches.map { $0 ? .identical : .different } ?? .unverified
            } catch let error as CancellationError {
              throw error
            } catch {
              status = .unreadable
            }
            try Task.checkCancellation()
          }
          entries.append(
            Entry(
              relativePath: path, status: status, localSize: file?.size, remoteSize: object?.size,
              remoteKey: object?.key, isNewerHere: isNewerHere))
          checkedFiles += 1
        }
      } catch {
        guard !Task.isCancelled else { return }
        failure = AppModel.failure(for: error)
      }
      isRunning = false
    }
  }

  /// Stops comparing and keeps the entries checked so far.
  func cancel() {
    task?.cancel()
    task = nil
    isRunning = false
  }

  /// The entries as RFC 4180 CSV with a header row. Values a spreadsheet would run as a formula get a
  /// leading `'`, since S3 keys are attacker-controlled.
  func csv() -> String {
    func field(_ value: String) -> String {
      // Scalars, not Characters: "\r\n" is one Character.
      let value =
        value.unicodeScalars.first.map { "=+-@\t\r".unicodeScalars.contains($0) } == true
        ? "'" + value : value
      return value.contains { $0 == "," || $0 == "\"" || $0.isNewline }
        ? "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : value
    }
    let rows = entries.map { entry in
      [
        entry.relativePath, entry.status.rawValue, entry.localSize.map(String.init) ?? "",
        entry.remoteSize.map(String.init) ?? "",
      ].map(field).joined(separator: ",")
    }
    return (["path,status,local_size,remote_size"] + rows).map { $0 + "\r\n" }.joined()
  }

  /// `.DS_Store` and AppleDouble `._*` files Finder leaves behind; skipped on both sides.
  private nonisolated static func isFinderJunk(_ path: String) -> Bool {
    let name = (path as NSString).lastPathComponent
    return name == ".DS_Store" || name.hasPrefix("._")
  }

  /// Regular files below `folder` by NFC relative path, and the folders in it that can't be opened, each ending in
  /// "/". Finder junk and symbolic links are skipped.
  @concurrent private nonisolated static func localFiles(in folder: URL) async throws
    -> (files: [String: LocalFile], unreadable: [String])
  {
    guard canOpen(folder), let enumerator = FileManager.default.enumerator(atPath: folder.path) else {
      throw S3Failure(category: .localFile, message: "The local folder couldn’t be read.")
    }
    var files: [String: LocalFile] = [:]
    var unreadable: [String] = []
    while let path = enumerator.nextObject() as? String {
      try Task.checkCancellation()
      guard !isFinderJunk(path), let attributes = enumerator.fileAttributes else { continue }
      let url = folder.appendingPathComponent(path)
      let relativePath = path.precomposedStringWithCanonicalMapping
      switch attributes[.type] as? FileAttributeType {
      case .typeRegular:
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        files[relativePath] = (url, size, attributes[.modificationDate] as? Date ?? .distantFuture)
      // The enumerator passes over these without a word. One deleted meanwhile is no problem.
      case .typeDirectory where !canOpen(url) && FileManager.default.fileExists(atPath: url.path):
        unreadable.append(relativePath + "/")
        enumerator.skipDescendants()
      default: break
      }
    }
    return (files, unreadable)
  }

  /// Tried rather than asked, since macOS also refuses folders whose permissions look fine.
  private nonisolated static func canOpen(_ folder: URL) -> Bool {
    guard let directory = opendir(folder.path) else { return false }
    closedir(directory)
    return Darwin.access(folder.path, X_OK) == 0
  }

  /// Whether the file reproduces `eTag`: a plain MD5, or a multipart "md5-N" for a known part size. When N is what
  /// Bucketdeck's own upload makes, or 1, another digest means other content. Nil when only another tool's unknown
  /// part size could explain the ETag, so the content can't be proven either way.
  @concurrent private nonisolated static func matches(_ file: URL, size: Int64, eTag: String) async throws
    -> Bool?
  {
    let tag = eTag.trimmingCharacters(in: CharacterSet(charactersIn: "\"")).lowercased()
    let pieces = tag.split(separator: "-")
    guard pieces.count == 2 else {
      return pieces.count == 1 ? try await eTags(of: file, partSizes: [nil]) == [tag] : nil
    }
    // S3 caps uploads at 10,000 parts; a larger count can't be real and would overflow the arithmetic below.
    guard let parts = Int64(pieces[1]), (1...10_000).contains(parts) else { return nil }
    let mebibyte: Int64 = 1 << 20
    let own = SotoS3Repository.partSize(for: size, minimum: SotoS3Repository.singlePutLimit)
    let implied = ((size + parts - 1) / parts + mebibyte - 1) / mebibyte * mebibyte
    var partSizes: [Int64] = []
    // 512 MiB is what Bucketdeck copies with inside a bucket.
    for partSize in [own, implied] + [8, 16, 5, 15, 32, 64, 512].map({ $0 * mebibyte })
    where partSize > 0 && (size + partSize - 1) / partSize == parts && !partSizes.contains(partSize) {
      partSizes.append(partSize)
    }
    guard !partSizes.isEmpty else { return nil }
    if try await eTags(of: file, partSizes: partSizes).contains(tag) { return true }
    return parts == 1 || partSizes.contains(own) ? false : nil
  }

  /// The ETag the file would get, uploaded in parts of each size; nil stands for one request. Internal for tests.
  @concurrent nonisolated static func eTags(of file: URL, partSizes: [Int64?]) async throws -> [String] {
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    var uploads = partSizes.map { (partSize: $0, part: Insecure.MD5(), filled: Int64(0), digests: Data()) }
    while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
      try Task.checkCancellation()
      for index in uploads.indices {
        guard let partSize = uploads[index].partSize else {
          uploads[index].part.update(data: chunk)
          continue
        }
        var rest = chunk
        while !rest.isEmpty {
          let piece = rest.prefix(Int(min(partSize - uploads[index].filled, Int64(rest.count))))
          rest = rest.dropFirst(piece.count)
          uploads[index].part.update(data: piece)
          uploads[index].filled += Int64(piece.count)
          guard uploads[index].filled == partSize else { continue }
          uploads[index].digests.append(contentsOf: uploads[index].part.finalize())
          uploads[index].part = Insecure.MD5()
          uploads[index].filled = 0
        }
      }
    }
    return uploads.map { upload in
      guard upload.partSize != nil else { return hex(upload.part.finalize()) }
      let digests = upload.filled == 0 ? upload.digests : upload.digests + Data(upload.part.finalize())
      return hex(Insecure.MD5.hash(data: digests)) + "-\(digests.count / Insecure.MD5.byteCount)"
    }
  }

  private nonisolated static func hex(_ digest: some Sequence<UInt8>) -> String {
    digest.map { String(format: "%02x", $0) }.joined()
  }

  private typealias LocalFile = (url: URL, size: Int64, modified: Date)
}
