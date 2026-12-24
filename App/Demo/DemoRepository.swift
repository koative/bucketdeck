import BucketdeckCore
import CryptoKit
import Foundation

extension ConnectionProfile {
  /// One of the sample connections, which live in memory and never reach the network.
  var isDemo: Bool { DemoRepository.profiles.contains { $0.id == id } }

  /// The service behind this connection; the samples stand in for a real one so its prices apply.
  var provider: ProviderPreset {
    if id == DemoRepository.offsite.id { return .cloudflareR2 }
    return isDemo ? .amazon : ProviderPreset(endpoint: endpoint)
  }
}

/// The storage of a fictional design brand, to try the app without an account. Everything works on it, changes
/// included; they are gone when the app quits.
actor DemoRepository: S3Repository {
  static let studio = profile(
    "7D0A6A52-0C1D-4B7E-9A51-3B2F1D5E0A01", "Kestrel Studio", region: "eu-central-1",
    favorites: ["campaigns/2026-autumn/", "footage/", "deliverables/"])
  static let offsite = profile(
    "7D0A6A52-0C1D-4B7E-9A51-3B2F1D5E0A02", "Kestrel Offsite", region: "auto")
  #if os(macOS)
    static let profiles = [studio, offsite]
  #else
    /// The empty second one is for trying backups and copies between services, which only the Mac app has.
    static let profiles = [studio]
  #endif
  static let credentials = S3Credentials(accessKeyID: "sample", secretAccessKey: "sample")

  /// `.invalid` never resolves, so even a request that slipped past the routing would go nowhere.
  private static func profile(
    _ id: String, _ name: String, region: String, favorites: [String] = []
  ) -> ConnectionProfile {
    ConnectionProfile(
      id: UUID(uuidString: id)!, name: name, endpoint: try! S3Endpoint("https://demo.bucketdeck.invalid"),
      region: region, addressingStyle: .path, credentialReference: UUID(uuidString: id)!,
      credentialSource: .awsProfile("bucketdeck-sample"),
      favorites: favorites.compactMap { try? S3Location(bucket: "kestrel-studio", prefix: $0) },
      allowsChanges: true)
  }

  private enum Body {
    case data(Data)
    case file(URL)
    /// Stands in for a big file: reads as zeros and downloads as a sparse file.
    case placeholder
  }

  private struct Version {
    var id = UUID().uuidString.lowercased()
    var modified: Date
    var size: Int64
    var body: Body
    var storageClass = "STANDARD"
    var headers = ObjectHeaders()
    var tags: [String: String] = [:]
    var isDeleteMarker = false
    var eTag = ""
  }

  private struct Item {
    let key: String
    /// Newest first.
    var versions: [Version]
    var current: Version? { versions.first.flatMap { $0.isDeleteMarker ? nil : $0 } }
  }

  private struct Bucket {
    var items: [[UInt8]: Item] = [:]
    var pending: [(upload: PendingUpload, size: Int64)] = []
    var versioning = BucketVersioning.enabled

    /// Items below `prefix` in S3's byte order.
    func sorted(_ prefix: String) -> [Item] {
      items.filter { $0.key.starts(with: prefix.utf8) }
        .sorted { $0.key.lexicographicallyPrecedes($1.key) }.map(\.value)
    }
  }

  private let assets: [URL]
  private let now: Date
  /// Built on first use, so people who never open the samples don't pay for them.
  private lazy var buckets: [UUID: [String: Bucket]] = {
    var seed = Seed(now: now, assets: assets)
    return [
      Self.studio.id: ["kestrel-studio": seed.studio(), "kestrel-platform": seed.platform()],
      Self.offsite.id: ["kestrel-offsite": Bucket(versioning: .disabled)],
    ]
  }()

  init(assets: [URL] = DemoRepository.bundledAssets, now: Date = .now) {
    self.assets = assets
    self.now = now
  }

  static var bundledAssets: [URL] {
    (Bundle.main.urls(forResourcesWithExtension: nil, subdirectory: "studio") ?? [])
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  /// The bundled file behind a sample object, for players that need a URL to stream from.
  static func bundledFile(forKey key: String) -> URL? {
    bundledAssets.first { $0.lastPathComponent == (key as NSString).lastPathComponent }
  }

  // MARK: Reading

  func listBuckets(profile: ConnectionProfile, credentials: S3Credentials) -> [String] {
    buckets[profile.id, default: [:]].keys.sorted()
  }

  func listObjects(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, prefix: String,
    continuationToken: String?
  ) throws -> ObjectPage {
    let (prefixes, items) = Self.split(
      try find(profile, bucket).sorted(prefix).filter { $0.current != nil }, prefix)
    return ObjectPage(prefixes: prefixes, objects: items.compactMap(Self.summary), nextToken: nil)
  }

  func listAllObjects(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, prefix: String,
    continuationToken: String?
  ) throws -> ObjectPage {
    ObjectPage(
      prefixes: [], objects: try find(profile, bucket).sorted(prefix).compactMap(Self.summary), nextToken: nil
    )
  }

  func listObjectVersions(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, prefix: String,
    delimiter: String?, keyMarker: String?, versionIDMarker: String?
  ) throws -> VersionPage {
    let all = try find(profile, bucket).sorted(prefix)
    let (prefixes, items) = delimiter == nil ? ([], all) : Self.split(all, prefix)
    let versions = items.flatMap { item in
      item.versions.enumerated().map { index, version in
        ObjectVersion(
          key: item.key, versionID: version.id, isLatest: index == 0, isDeleteMarker: version.isDeleteMarker,
          lastModified: version.modified, size: version.size, eTag: version.eTag,
          storageClass: version.storageClass)
      }
    }
    return VersionPage(prefixes: prefixes, versions: versions, nextKeyMarker: nil, nextVersionIDMarker: nil)
  }

  func objectDetails(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, versionID: String?
  ) throws -> ObjectDetails {
    let version = try version(profile, bucket, key, versionID)
    return ObjectDetails(
      contentType: version.headers.contentType ?? ObjectChanges.contentType(forKey: key),
      cacheControl: version.headers.cacheControl, contentEncoding: version.headers.contentEncoding,
      contentDisposition: version.headers.contentDisposition,
      contentLanguage: version.headers.contentLanguage,
      contentLength: version.size, eTag: version.eTag, lastModified: version.modified,
      storageClass: version.storageClass, serverSideEncryption: "AES256", versionID: version.id,
      metadata: version.headers.metadata, tags: version.tags)
  }

  func readObjectBytes(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, range: Range<Int64>
  ) throws -> Data {
    let version = try version(profile, bucket, key, nil)
    let range = range.clamped(to: 0..<version.size)
    switch version.body {
    case .placeholder: return Data(count: range.count)
    case .data(let data): return data[range.map(Int.init)]
    case .file(let url):
      return try Data(contentsOf: url, options: .mappedIfSafe)[range.map(Int.init)]
    }
  }

  /// A page on our site that says what a real link does. Browsers don't send what follows the #, so the name stays
  /// with whoever opens it.
  func presignedURL(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, versionID: String?,
    expiresIn: Duration, downloadFileName: String?
  ) -> URL {
    var link = URLComponents(string: "https://bucketdeck.com/sample-link/")!
    link.fragment = (key as NSString).lastPathComponent
    return link.url!
  }

  func resolveAWSProfile(_ name: String) -> S3Credentials { Self.credentials }

  func downloadObject(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, versionID: String?,
    to destination: URL, maximumBytes: Int64, progress: @escaping @Sendable (_ bytesReceived: Int64) -> Void
  ) throws {
    let version = try version(profile, bucket, key, versionID)
    guard version.size <= maximumBytes else {
      throw S3Failure(category: .localFile, message: "This file is too large to preview.")
    }
    do {
      switch version.body {
      case .data(let data): try data.write(to: destination, options: .atomic)
      case .file(let url):
        try Data(contentsOf: url, options: .mappedIfSafe).write(to: destination, options: .atomic)
      case .placeholder:
        try Data().write(to: destination, options: .atomic)
        let handle = try FileHandle(forWritingTo: destination)
        try handle.truncate(atOffset: UInt64(version.size))
        try handle.close()
      }
    } catch {
      throw S3Failure(
        category: .localFile, message: "The file couldn’t be saved.",
        technicalDetail: error.localizedDescription)
    }
    progress(version.size)
  }

  func bucketVersioning(profile: ConnectionProfile, credentials: S3Credentials, bucket: String) throws
    -> BucketVersioning
  { try find(profile, bucket).versioning }

  // MARK: Changing

  func uploadFile(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, from source: URL,
    headers: ObjectHeaders, progress: @escaping @Sendable (_ bytesSent: Int64) -> Void
  ) throws {
    let data: Data
    do {
      data = try Data(contentsOf: source, options: .mappedIfSafe)
    } catch {
      throw S3Failure(
        category: .localFile, message: "“\(source.lastPathComponent)” couldn’t be read.",
        technicalDetail: error.localizedDescription)
    }
    // Small files are copied. Big ones are read from the Mac, or stand empty when the file is a temporary one
    // about to be deleted.
    let isSmall = data.count <= 32 << 20
    let isTemporary = source.path.hasPrefix(FileManager.default.temporaryDirectory.path)
    let body: Body = isSmall ? .data(Data([UInt8](data))) : isTemporary ? .placeholder : .file(source)
    try put(
      Version(
        modified: .now, size: Int64(data.count), body: body, headers: headers,
        eTag: isSmall ? Self.eTag(data) : "\"\(UUID().uuidString.lowercased())-1\""),
      key, profile, bucket)
    progress(Int64(data.count))
  }

  func putEmptyObject(profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String)
    throws
  {
    try put(
      Version(modified: .now, size: 0, body: .data(Data()), eTag: Self.eTag(Data())), key, profile, bucket)
  }

  func copyObject(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, sourceKey: String,
    sourceVersionID: String?, destinationKey: String, headers: ObjectHeaders?
  ) throws {
    var version = try version(profile, bucket, sourceKey, sourceVersionID)
    version.id = UUID().uuidString.lowercased()
    version.modified = .now
    if let headers { version.headers = headers }
    try put(version, destinationKey, profile, bucket)
  }

  func deleteObjects(profile: ConnectionProfile, credentials: S3Credentials, bucket: String, keys: [String])
    throws -> [DeleteFailure]
  {
    var target = try find(profile, bucket)
    for id in keys.map({ Array($0.utf8) }) {
      if target.versioning == .enabled, target.items[id] != nil {
        target.items[id]?.versions.insert(
          Version(modified: .now, size: 0, body: .placeholder, isDeleteMarker: true), at: 0)
      } else {
        target.items[id] = nil
      }
    }
    buckets[profile.id]?[bucket] = target
    return []
  }

  func putObjectTags(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String,
    tags: [String: String]
  ) throws {
    _ = try version(profile, bucket, key, nil)
    buckets[profile.id]?[bucket]?.items[Array(key.utf8)]?.versions[0].tags = tags
  }

  func createBucket(profile: ConnectionProfile, credentials: S3Credentials, bucket: String) throws {
    guard buckets[profile.id]?[bucket] == nil else {
      throw S3Failure(category: .service, message: "A bucket with this name already exists.")
    }
    buckets[profile.id, default: [:]][bucket] = Bucket(versioning: .disabled)
  }

  func enableVersioning(profile: ConnectionProfile, credentials: S3Credentials, bucket: String) throws {
    _ = try find(profile, bucket)
    buckets[profile.id]?[bucket]?.versioning = .enabled
  }

  func listPendingUploads(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, prefix: String
  ) throws -> [PendingUpload] {
    try find(profile, bucket).pending.map(\.upload).filter { $0.key.utf8.starts(with: prefix.utf8) }
  }

  func pendingUploadSize(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, upload: PendingUpload
  ) throws -> Int64 { try find(profile, bucket).pending.first { $0.upload == upload }?.size ?? 0 }

  func abortPendingUpload(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, upload: PendingUpload
  ) throws {
    _ = try find(profile, bucket)
    buckets[profile.id]?[bucket]?.pending.removeAll { $0.upload == upload }
  }

  // MARK: Helpers

  private func find(_ profile: ConnectionProfile, _ bucket: String) throws -> Bucket {
    guard let found = buckets[profile.id]?[bucket] else {
      throw S3Failure(category: .notFound, message: "This sample bucket doesn’t exist.")
    }
    return found
  }

  private func version(_ profile: ConnectionProfile, _ bucket: String, _ key: String, _ versionID: String?)
    throws
    -> Version
  {
    let item = try find(profile, bucket).items[Array(key.utf8)]
    let version = versionID.flatMap { id in item?.versions.first { $0.id == id } } ?? item?.current
    guard let version, !version.isDeleteMarker else {
      throw S3Failure(category: .notFound, message: "This file no longer exists.")
    }
    return version
  }

  private func put(_ version: Version, _ key: String, _ profile: ConnectionProfile, _ bucket: String) throws {
    var target = try find(profile, bucket)
    let id = Array(key.utf8)
    let older = target.versioning == .enabled ? target.items[id]?.versions ?? [] : []
    target.items[id] = Item(key: key, versions: [version] + older)
    buckets[profile.id]?[bucket] = target
  }

  /// Folder prefixes directly below `prefix`, and the items that aren't in one of them.
  private static func split(_ items: [Item], _ prefix: String) -> ([String], [Item]) {
    var prefixes: [String] = []
    var direct: [Item] = []
    for item in items {
      let rest = item.key.utf8.dropFirst(prefix.utf8.count)
      if let slash = rest.firstIndex(of: UInt8(ascii: "/")) {
        let folder = String(decoding: item.key.utf8[...slash], as: UTF8.self)
        if prefixes.last != folder { prefixes.append(folder) }
      } else {
        direct.append(item)
      }
    }
    return (prefixes, direct)
  }

  private static func summary(_ item: Item) -> ObjectSummary? {
    item.current.map {
      ObjectSummary(
        key: item.key, size: $0.size, lastModified: $0.modified, eTag: $0.eTag, storageClass: $0.storageClass)
    }
  }

  private static func eTag(_ data: Data) -> String {
    "\"" + Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined() + "\""
  }

  // MARK: Sample data

  /// Builds the buckets, dated back from `now` so the ages that matter for costs always hold.
  private struct Seed {
    let now: Date
    /// The sample photos and videos, by file name.
    let assets: [(url: URL, size: Int64, eTag: String)]
    /// A fixed sequence, so every launch shows the same files.
    private var state: UInt64 = 20_261_223

    init(now: Date, assets: [URL]) {
      self.now = now
      self.assets = assets.compactMap { url in
        (try? Data(contentsOf: url, options: .mappedIfSafe)).map { (url, Int64($0.count), eTag($0)) }
      }
    }

    private mutating func random(_ range: Range<Int64>) -> Int64 {
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return range.lowerBound + Int64((state >> 33) % UInt64(range.count))
    }

    private func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }

    private func day(_ days: Double, _ format: String = "yyyy-MM-dd") -> String {
      let formatter = DateFormatter()
      formatter.locale = Locale(identifier: "en_US_POSIX")
      formatter.dateFormat = format
      return formatter.string(from: ago(days))
    }

    private func big(_ size: Int64, _ days: Double, _ storageClass: String = "STANDARD") -> Version {
      // Big files are uploaded in parts, so their ETag isn't an MD5.
      Version(
        modified: ago(days), size: size, body: .placeholder, storageClass: storageClass,
        eTag: "\"\(String(format: "%032x", size))-\(max(1, size >> 24))\"")
    }

    private func text(_ text: String, _ days: Double) -> Version {
      let data = Data(text.utf8)
      return Version(modified: ago(days), size: Int64(data.count), body: .data(data), eTag: eTag(data))
    }

    private func asset(_ index: Int, _ days: Double) -> Version {
      let asset = assets[index]
      return Version(modified: ago(days), size: asset.size, body: .file(asset.url), eTag: asset.eTag)
    }

    private static let megabyte: Int64 = 1_000_000
    private static let gigabyte: Int64 = 1_000_000_000

    private func add(_ bucket: inout Bucket, _ key: String, _ versions: Version...) {
      bucket.items[Array(key.utf8)] = Item(key: key, versions: versions)
    }

    mutating func studio() -> Bucket {
      var bucket = Bucket()
      let campaign = "campaigns/2026-autumn/"
      for index in assets.indices {
        var version = asset(index, 62 - Double(index))
        version.headers.metadata = ["campaign": "aw26", "photographer": "studio"]
        version.tags = ["season": "autumn", "usage": "web"]
        add(&bucket, campaign + assets[index].url.lastPathComponent, version)
      }
      add(
        &bucket, campaign + "shot-list.md",
        text(
          "# Kestrel AW26: shot list\n\n"
            + assets.map { "- [x] \($0.url.deletingPathExtension().lastPathComponent)\n" }.joined(), 48),
        text("# Kestrel AW26: shot list\n\nDraft.\n", 70))
      add(&bucket, campaign + "aw26-selects.zip", big(486 * Self.megabyte, 47))
      // Deleted last week, so Show Deleted Files has something to bring back.
      if let cover = assets.firstIndex(where: { $0.url.lastPathComponent.contains("lamp-night") }) {
        add(
          &bucket, campaign + "aw26-cover-v1.jpg",
          Version(modified: ago(6), size: 0, body: .placeholder, isDeleteMarker: true), asset(cover, 58))
      }
      for (name, size, age) in [
        ("2025-autumn", 9.4, 440.0), ("2026-spring", 11.9, 300), ("2026-summer", 14.2, 190),
        ("2026-autumn", 17.6, 55),
      ] {
        for reel in 1...4 {
          let bytes = Int64(size * Double(Self.gigabyte)) + random(0..<2 * Self.gigabyte)
          add(&bucket, "masters/\(name)/reel-\(reel)-prores.mov", big(bytes, age - Double(reel)))
        }
        add(&bucket, "masters/\(name)/final-mix.wav", big(1_840 * Self.megabyte, age - 6))
        for (index, cut) in ["60s-16x9", "30s-16x9", "15s-9x16", "15s-1x1"].enumerated() {
          let bytes = (16_800 >> Int64(index)) * Self.megabyte + random(0..<300 * Self.megabyte)
          add(&bucket, "deliverables/\(name)/kestrel-\(cut).mov", big(bytes, age - 9))
        }
      }
      for shoot in 1...6 {
        let age = 58 + Double(shoot) * 62
        for clip in 1...9 {
          add(
            &bucket,
            "footage/\(day(age))/A\(String(format: "%03d", shoot))_C\(String(format: "%03d", clip)).braw",
            big(random(2 * Self.gigabyte..<9 * Self.gigabyte), age))
        }
        for frame in 1...40 {
          add(
            &bucket, "photography/\(day(age))/KS_\(String(format: "%04d", shoot * 700 + frame)).arw",
            big(random(41 * Self.megabyte..<58 * Self.megabyte), age))
        }
        add(
          &bucket, "photography/\(day(age))/all-frames.zip",
          big(random(11 * Self.gigabyte..<19 * Self.gigabyte), age - 1))
      }
      // An edit saved over itself for weeks: one file in the folder, every save still stored.
      let project = "projects/aw26-film.prproj"
      bucket.items[Array(project.utf8)] = Item(
        key: project,
        versions: (0..<34).map { big((1_900 - Int64($0) * 31) * Self.megabyte, 3 + Double($0) * 1.4) })
      for name in ["logo-primary.svg", "logo-reversed.svg"] {
        add(
          &bucket, "brand/\(name)",
          text(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 120 60\">"
              + "<path fill=\"#1f4fe0\" d=\"M10 40 60 10l50 30-50-12z\"/></svg>\n", 210))
      }
      add(
        &bucket, "brand/guidelines.md", text("# Kestrel brand\n\nCobalt, coral, amber and violet.\n", 204))
      bucket.pending = [
        pending("masters/2026-autumn/director-cut-prores.mov", 41 * Self.gigabyte, days: 96),
        pending("masters/2026-summer/drone-raw-07.mov", 27 * Self.gigabyte, days: 173),
        pending("campaigns/2026-autumn/aw26-lookbook.zip", 2_300 * Self.megabyte, days: 0.05),
      ]
      return bucket
    }

    private func pending(_ key: String, _ size: Int64, days: Double) -> (PendingUpload, Int64) {
      let upload = PendingUpload(
        key: key, uploadID: "sample-\(key.utf8.count)-\(size)", started: ago(days), storageClass: "STANDARD")
      return (upload, size)
    }

    mutating func platform() -> Bucket {
      var bucket = Bucket()
      for age in 1...30 {
        let days = Double(age)
        add(
          &bucket, "backups/postgres/daily/prod-\(day(days)).sql.gz",
          big(6_400 * Self.megabyte - Int64(age) * 21 * Self.megabyte, days))
        add(&bucket, "backups/redis/sessions-\(day(days)).rdb.gz", big(random(40..<90) * Self.megabyte, days))
      }
      for month in 1...14 {
        let days = Double(month) * 30.5
        add(
          &bucket, "backups/postgres/monthly/prod-\(day(days, "yyyy-MM")).sql.gz",
          big((78 - Int64(month) * 3) * Self.gigabyte, days))
      }
      // The same key written every night: only the newest is listed, all of them are stored.
      let id = "backups/postgres/latest.sql.gz"
      bucket.items[Array(id.utf8)] = Item(
        key: id,
        versions: (1...28).map { big(6_400 * Self.megabyte - Int64($0) * 21 * Self.megabyte, Double($0)) })
      for year in ["2023", "2024"] {
        for quarter in 1...4 {
          add(
            &bucket, "archive/\(year)/events-q\(quarter).parquet",
            big(random(120..<260) * Self.gigabyte, year == "2023" ? 1000 : 640, "DEEP_ARCHIVE"))
        }
      }
      for age in 0..<45 {
        for hour in stride(from: 0, to: 24, by: 3) {
          add(
            &bucket, "logs/api/\(day(Double(age), "yyyy/MM/dd"))/\(String(format: "%02d", hour)).jsonl.gz",
            big(random(24..<96) * Self.megabyte, Double(age) + 0.2))
        }
      }
      for month in 1...10 {
        let rows = (0..<240).map { row in
          "\(day(Double(month) * 30.5, "yyyy-MM"))-\(String(format: "%02d", row % 28 + 1)),KST-\(100_000 + row),"
            + "AW26-\(row % 14),\(["EU-WEST", "EU-NORTH", "US-EAST", "APAC"][row % 4]),\(row % 4 + 1),"
            + "\(20 + row * 37 % 400).00"
        }
        add(
          &bucket, "exports/orders-\(day(Double(month) * 30.5, "yyyy-MM")).csv",
          text(
            "date,order_id,sku,region,quantity,revenue_eur\n" + rows.joined(separator: "\n") + "\n",
            Double(month) * 30.5))
      }
      for (index, version) in ["2.4.0", "2.3.2", "2.3.1"].enumerated() {
        let folder = "releases/desktop/v\(version)/"
        let days = 20 + Double(index) * 34
        add(
          &bucket, folder + "Kestrel-\(version)-universal.dmg",
          big((186 - Int64(index) * 6) * Self.megabyte, days))
        add(&bucket, folder + "latest.json", text("{\"version\":\"\(version)\"}\n", days))
      }
      let photos = assets.indices.filter { assets[$0].url.pathExtension == "jpg" }
      for index in 0..<(photos.isEmpty ? 0 : 320) {
        let name = (0..<4).map { _ in String(format: "%04x", random(0..<65_536)) }.joined(separator: "-")
        add(
          &bucket, "user-uploads/\(name).jpg", asset(photos[index % photos.count], Double(random(1..<400))))
      }
      bucket.pending = [
        pending("backups/postgres/monthly/prod-\(day(122, "yyyy-MM")).sql.gz", 52 * Self.gigabyte, days: 122),
        pending("archive/2024/events-q3.parquet", 88 * Self.gigabyte, days: 410),
        pending("backups/postgres/daily/prod-\(day(17)).sql.gz", 3 * Self.gigabyte, days: 17),
      ]
      return bucket
    }
  }
}

extension Range<Int64> {
  fileprivate func map(_ transform: (Int64) -> Int) -> Range<Int> {
    transform(lowerBound)..<transform(upperBound)
  }
}
