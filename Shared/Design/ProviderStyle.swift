import BucketdeckCore
import SwiftUI

extension ProviderPreset {
  /// The app's own colour per service, so connections are easy to tell apart. Not the services' logos.
  var tint: Color {
    switch self {
    case .amazon: .orange
    case .cloudflareR2: .indigo
    case .backblazeB2: .red
    case .wasabi: .green
    case .digitalOceanSpaces: .blue
    case .hetzner: .pink
    case .other: .gray
    }
  }

  var symbol: String {
    switch self {
    case .amazon: "shippingbox.fill"
    case .cloudflareR2: "cloud.fill"
    case .backblazeB2: "flame.fill"
    case .wasabi: "leaf.fill"
    case .digitalOceanSpaces: "drop.fill"
    case .hetzner: "server.rack"
    case .other: "externaldrive.fill"
    }
  }

  /// The service's own guide to creating S3 keys.
  var keysPage: URL? {
    switch self {
    case .amazon:
      URL(string: "https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_access-keys.html")
    case .cloudflareR2: URL(string: "https://developers.cloudflare.com/r2/api/tokens/")
    case .backblazeB2:
      URL(string: "https://www.backblaze.com/docs/cloud-storage-create-and-manage-app-keys")
    case .wasabi: URL(string: "https://docs.wasabi.com/docs/creating-a-new-access-key")
    case .digitalOceanSpaces:
      URL(string: "https://docs.digitalocean.com/products/spaces/how-to/manage-access/")
    case .hetzner:
      URL(string: "https://docs.hetzner.com/storage/object-storage/getting-started/generating-s3-keys/")
    case .other: nil
    }
  }
}

/// A connection's mark: its service's symbol on a tinted tile.
struct ProviderBadge: View {
  let provider: ProviderPreset
  var size: CGFloat = 24

  var body: some View {
    Image(systemName: provider.symbol)
      .font(.system(size: size * 0.48, weight: .semibold))
      .foregroundStyle(.white)
      .frame(width: size, height: size)
      .background(provider.tint.gradient, in: .rect(cornerRadius: size * 0.26, style: .continuous))
      .accessibilityHidden(true)
  }
}
