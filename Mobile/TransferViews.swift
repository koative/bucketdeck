import BucketdeckCore
import SwiftUI

/// The running transfer, resting on the tab bar like the song that is playing.
struct TransferPill: View {
  let job: TransferCenter.Job
  let open: () -> Void
  @Environment(TransferCenter.self) private var transfers
  @Environment(\.tabViewBottomAccessoryPlacement) private var placement

  var body: some View {
    HStack(spacing: 12) {
      Button(action: open) {
        HStack(spacing: 12) {
          JobRing(job: job).frame(width: 26, height: 26)
          VStack(alignment: .leading, spacing: 1) {
            Text(job.headline).font(.subheadline.weight(.medium)).lineLimit(1).truncationMode(.middle)
            if placement != .inline, let detail = job.detail {
              Text(detail).font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            }
          }
          Spacer(minLength: 0)
        }
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      if job.state == .running {
        Button("Cancel", systemImage: "xmark") { transfers.cancel(job.id) }
          .labelStyle(.iconOnly).foregroundStyle(.secondary)
      } else {
        Button("Dismiss", systemImage: "xmark") { transfers.dismiss(job.id) }
          .labelStyle(.iconOnly).foregroundStyle(.secondary)
      }
    }
    .padding(.horizontal, 16)
    .animation(.snappy, value: job.state)
  }
}

private struct JobRing: View {
  let job: TransferCenter.Job

  var body: some View {
    ZStack {
      switch job.state {
      case .running:
        Circle().stroke(.quaternary, lineWidth: 3)
        Circle().trim(from: 0, to: job.fraction ?? 0.04)
          .stroke(.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
          .rotationEffect(.degrees(-90))
          .animation(.linear(duration: 0.15), value: job.fraction)
        Image(systemName: job.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(.tint)
      case .done: Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
      case .failed: Image(systemName: "exclamationmark.circle.fill").font(.title2).foregroundStyle(.orange)
      case .skipped, .cancelled:
        Image(systemName: "minus.circle.fill").font(.title2).foregroundStyle(.secondary)
      }
    }
    .transition(.symbolEffect)
    .accessibilityHidden(true)
  }
}

extension TransferCenter.Job {
  /// "Uploading “a.jpg”" while it runs, "Uploaded “a.jpg”" once it is done.
  var headline: String {
    guard state == .done else { return title }
    let done = [
      "Uploading": "Uploaded", "Deleting": "Deleted", "Moving": "Moved", "Renaming": "Renamed",
      "Creating": "Created", "Restoring": "Restored",
    ]
    let words = title.split(separator: " ", maxSplits: 1).map(String.init)
    guard words.count == 2, let past = done[words[0]] else { return title }
    return "\(past) \(words[1])"
  }

  var detail: String? {
    switch state {
    case .running:
      guard let progress else { return nil }
      if isStepwise, progress.totalFiles > 1 {
        return "\(progress.completedFiles + 1) of \(progress.totalFiles)"
      }
      guard progress.totalBytes > 0 else { return nil }
      let bytes = ByteCountFormatStyle(style: .file)
      return "\(progress.receivedBytes.formatted(bytes)) of \(progress.totalBytes.formatted(bytes))"
    case .done: return done > 1 ? countLabel(done, "file") : nil
    case .skipped: return "Skipped, it’s already there"
    case .failed(let message): return message
    case .cancelled: return "Stopped"
    }
  }
}

struct TransfersView: View {
  @Environment(TransferCenter.self) private var transfers
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var link: LinkRequest?

  private struct LinkRequest: Identifiable {
    let id = UUID()
    let row: BrowserRow
    let source: AppModel.DownloadSource
  }

  var body: some View {
    NavigationStack {
      List(transfers.jobs) { job in
        HStack(spacing: 14) {
          JobRing(job: job).frame(width: 30, height: 30)
          VStack(alignment: .leading, spacing: 3) {
            Text(job.headline).lineLimit(1).truncationMode(.middle)
            Text(job.detail ?? job.started.formatted(date: .omitted, time: .shortened))
              .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
          }
          Spacer()
          if job.state == .running {
            Button("Cancel", systemImage: "xmark.circle.fill") { transfers.cancel(job.id) }
              .labelStyle(.iconOnly).foregroundStyle(.secondary).buttonStyle(.plain)
          } else if let shared = job.shared, job.state == .done {
            Button("Share as Link", systemImage: "link") { Task { await share(shared.target, shared.key) } }
              .labelStyle(.iconOnly).buttonStyle(.bordered).buttonBorderShape(.circle)
          }
        }
        .padding(.vertical, 4)
      }
      .overlay {
        if transfers.jobs.isEmpty {
          ContentUnavailableView(
            "No transfers yet", systemImage: "arrow.up.arrow.down",
            description: Text("Uploads and changes to your files show up here."))
        }
      }
      .navigationTitle("Transfers")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
        ToolbarItem(placement: .topBarTrailing) {
          Button("Clear") { transfers.clearFinished() }
            .disabled(transfers.jobs.allSatisfy { $0.state == .running })
        }
      }
    }
    .presentationDetents([.medium, .large])
    .sheet(item: $link) { ShareLinkSheet(row: $0.row, source: $0.source) }
  }

  private func share(_ target: InsightTarget, _ key: String) async {
    guard let source = try? await app.downloadSource(for: target) else { return }
    let object = ObjectSummary(key: key, size: 0, lastModified: nil, eTag: nil)
    link = LinkRequest(row: BrowserRow(object: object, parentPrefix: target.location.prefix), source: source)
  }
}
