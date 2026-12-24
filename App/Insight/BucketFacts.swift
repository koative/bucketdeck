import BucketdeckCore
import SwiftUI

/// What the last complete Storage Overview of a bucket found, kept so its card can say so without a request.
struct BucketFacts: Codable, Equatable {
  let bytes: Int64
  let objects: Int
  /// Bytes per kind of file, by the kind's name.
  let kinds: [String: Int64]
  let measured: Date

  @MainActor init(_ summary: StorageSummary, measured: Date = .now) {
    bytes = summary.totalBytes
    objects = summary.objectCount
    self.measured = measured
    var kinds: [String: Int64] = [:]
    for node in summary.children {
      if node.isFolder {
        for (type, bytes) in summary.contents[node.id] ?? [:] {
          kinds["\(FileKind(fileExtension: type))", default: 0] += bytes
        }
      } else {
        kinds["\(FileKind(node))", default: 0] += node.bytes
      }
    }
    self.kinds = kinds
  }

  /// Largest first.
  @MainActor var parts: [(kind: FileKind, bytes: Int64)] {
    FileKind.allCases.compactMap { kind in kinds["\(kind)"].map { (kind: kind, bytes: $0) } }
      .filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
  }

  /// One preference per connection, so it can be removed with it.
  static func key(_ profileID: UUID) -> String { "bucketFacts.\(profileID.uuidString)" }

  static func load(_ data: Data?) -> [String: BucketFacts] {
    data.flatMap { try? JSONDecoder().decode([String: BucketFacts].self, from: $0) } ?? [:]
  }

  func save(bucket: String, profileID: UUID, in defaults: UserDefaults = .standard) {
    let key = Self.key(profileID)
    var all = Self.load(defaults.data(forKey: key))
    all[bucket] = self
    defaults.set(try? JSONEncoder().encode(all), forKey: key)
  }
}

/// A bar divided by what files are, e.g. mostly video with some archives.
struct KindBar: View {
  let parts: [(kind: FileKind, bytes: Int64)]

  var body: some View {
    GeometryReader { proxy in
      let total = max(1, parts.reduce(0) { $0 + $1.bytes })
      HStack(spacing: 2) {
        ForEach(parts, id: \.kind) { part in
          part.kind.color
            .frame(
              width: max(
                2, (proxy.size.width - CGFloat(parts.count - 1) * 2) * CGFloat(part.bytes) / CGFloat(total)))
        }
      }
    }
    .clipShape(.capsule)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(parts.prefix(3).map(\.kind.title).formatted())
  }
}
