import BucketdeckCore
import Foundation

/// Sends the sample connections to the in-memory samples and every other connection to the real adapter.
struct RoutingRepository: S3Repository {
  let live: any S3Repository
  let demo = DemoRepository()

  private func target(_ profile: ConnectionProfile) -> any S3Repository { profile.isDemo ? demo : live }

  func listBuckets(profile: ConnectionProfile, credentials: S3Credentials) async throws -> [String] {
    try await target(profile).listBuckets(profile: profile, credentials: credentials)
  }

  func listObjects(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, prefix: String,
    continuationToken: String?
  ) async throws -> ObjectPage {
    try await target(profile).listObjects(
      profile: profile, credentials: credentials, bucket: bucket, prefix: prefix,
      continuationToken: continuationToken)
  }

  func listAllObjects(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, prefix: String,
    continuationToken: String?
  ) async throws -> ObjectPage {
    try await target(profile).listAllObjects(
      profile: profile, credentials: credentials, bucket: bucket, prefix: prefix,
      continuationToken: continuationToken)
  }

  func listObjectVersions(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, prefix: String,
    delimiter: String?, keyMarker: String?, versionIDMarker: String?
  ) async throws -> VersionPage {
    try await target(profile).listObjectVersions(
      profile: profile, credentials: credentials, bucket: bucket, prefix: prefix, delimiter: delimiter,
      keyMarker: keyMarker, versionIDMarker: versionIDMarker)
  }

  func objectDetails(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, versionID: String?
  ) async throws -> ObjectDetails {
    try await target(profile).objectDetails(
      profile: profile, credentials: credentials, bucket: bucket, key: key, versionID: versionID)
  }

  func readObjectBytes(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, range: Range<Int64>
  ) async throws -> Data {
    try await target(profile).readObjectBytes(
      profile: profile, credentials: credentials, bucket: bucket, key: key, range: range)
  }

  func presignedURL(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, versionID: String?,
    expiresIn: Duration, downloadFileName: String?
  ) async throws -> URL {
    try await target(profile).presignedURL(
      profile: profile, credentials: credentials, bucket: bucket, key: key, versionID: versionID,
      expiresIn: expiresIn, downloadFileName: downloadFileName)
  }

  func resolveAWSProfile(_ name: String) async throws -> S3Credentials {
    name == Self.demoCredentials ? DemoRepository.credentials : try await live.resolveAWSProfile(name)
  }

  func downloadObject(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, versionID: String?,
    to destination: URL, maximumBytes: Int64, progress: @escaping @Sendable (_ bytesReceived: Int64) -> Void
  ) async throws {
    try await target(profile).downloadObject(
      profile: profile, credentials: credentials, bucket: bucket, key: key, versionID: versionID,
      to: destination, maximumBytes: maximumBytes, progress: progress)
  }

  func bucketVersioning(profile: ConnectionProfile, credentials: S3Credentials, bucket: String) async throws
    -> BucketVersioning
  {
    try await target(profile).bucketVersioning(profile: profile, credentials: credentials, bucket: bucket)
  }

  func uploadFile(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String, from source: URL,
    headers: ObjectHeaders, progress: @escaping @Sendable (_ bytesSent: Int64) -> Void
  ) async throws {
    try await target(profile).uploadFile(
      profile: profile, credentials: credentials, bucket: bucket, key: key, from: source, headers: headers,
      progress: progress)
  }

  func putEmptyObject(profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String)
    async throws
  {
    try await target(profile).putEmptyObject(
      profile: profile, credentials: credentials, bucket: bucket, key: key)
  }

  func copyObject(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, sourceKey: String,
    sourceVersionID: String?, destinationKey: String, headers: ObjectHeaders?
  ) async throws {
    try await target(profile).copyObject(
      profile: profile, credentials: credentials, bucket: bucket, sourceKey: sourceKey,
      sourceVersionID: sourceVersionID, destinationKey: destinationKey, headers: headers)
  }

  func deleteObjects(profile: ConnectionProfile, credentials: S3Credentials, bucket: String, keys: [String])
    async throws -> [DeleteFailure]
  {
    try await target(profile).deleteObjects(
      profile: profile, credentials: credentials, bucket: bucket, keys: keys)
  }

  func putObjectTags(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, key: String,
    tags: [String: String]
  ) async throws {
    try await target(profile).putObjectTags(
      profile: profile, credentials: credentials, bucket: bucket, key: key, tags: tags)
  }

  func createBucket(profile: ConnectionProfile, credentials: S3Credentials, bucket: String) async throws {
    try await target(profile).createBucket(profile: profile, credentials: credentials, bucket: bucket)
  }

  func enableVersioning(profile: ConnectionProfile, credentials: S3Credentials, bucket: String) async throws {
    try await target(profile).enableVersioning(profile: profile, credentials: credentials, bucket: bucket)
  }

  func listPendingUploads(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, prefix: String
  ) async throws -> [PendingUpload] {
    try await target(profile).listPendingUploads(
      profile: profile, credentials: credentials, bucket: bucket, prefix: prefix)
  }

  func pendingUploadSize(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, upload: PendingUpload
  ) async throws -> Int64 {
    try await target(profile).pendingUploadSize(
      profile: profile, credentials: credentials, bucket: bucket, upload: upload)
  }

  func abortPendingUpload(
    profile: ConnectionProfile, credentials: S3Credentials, bucket: String, upload: PendingUpload
  ) async throws {
    try await target(profile).abortPendingUpload(
      profile: profile, credentials: credentials, bucket: bucket, upload: upload)
  }

  private static let demoCredentials = "bucketdeck-sample"
}
