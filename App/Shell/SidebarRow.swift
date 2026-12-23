import BucketdeckCore
import SwiftUI

/// A connection in the sidebar: its service's badge, its name, and a lock while it is read-only.
struct SidebarConnectionRow: View {
  let profile: ConnectionProfile

  var body: some View {
    HStack(spacing: 8) {
      ProviderBadge(provider: profile.provider, size: 22)
      VStack(alignment: .leading, spacing: 0) {
        Text(profile.name).lineLimit(1).truncationMode(.tail)
        Text(profile.isDemo ? "Sample files" : profile.provider.title)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
      Spacer(minLength: 0)
      if !profile.allowsChanges {
        Image(systemName: "lock.fill")
          .font(.caption)
          .foregroundStyle(.secondary)
          .help("Read-only. Edit the connection to allow changes.")
          .accessibilityLabel("Read-only")
      }
    }
    .padding(.vertical, 2)
    .accessibilityElement(children: .combine)
  }
}

/// A bucket, or a folder in one, marked with the bucket's colour.
struct SidebarBucketRow: View {
  let bucket: String
  let symbol: String
  let title: String

  var body: some View {
    HStack(spacing: 8) {
      BucketTile(bucket: bucket, symbol: symbol, size: 18)
      Text(title).lineLimit(1).truncationMode(.middle)
    }
    .accessibilityElement(children: .combine)
  }
}
