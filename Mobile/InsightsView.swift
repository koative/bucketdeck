import BucketdeckCore
import SwiftUI

/// Every bucket with what it holds and costs.
struct InsightsHome: View {
  @Environment(Library.self) private var library

  private struct Entry: Identifiable {
    let target: InsightTarget
    let name: String
    let connection: String
    let facts: BucketMeasure?
    var id: InsightTarget { target }
  }

  private var entries: [Entry] {
    library.app.profiles.flatMap { profile in
      library.names(profile).compactMap { name in
        (try? S3Location(bucket: name)).map {
          Entry(
            target: InsightTarget(profileID: profile.id, location: $0), name: name, connection: profile.name,
            facts: library.facts(name, in: profile.id))
        }
      }
    }
    .sorted { ($0.facts?.bytes ?? -1, $1.name) > ($1.facts?.bytes ?? -1, $0.name) }
  }

  var body: some View {
    let entries = entries
    let measured = entries.compactMap(\.facts)
    let total = measured.reduce(0) { $0 + $1.bytes }
    NavigationStack {
      List {
        if !measured.isEmpty {
          Section {
            VStack(alignment: .leading, spacing: 16) {
              SplitRow {
                figure(
                  total.formatted(.byteCount(style: .file)),
                  "in \(countLabel(measured.count, "measured bucket"))")
              } trailing: {
                if let price = price(measured) { figure(price, "a month") }
              }
              GeometryReader { proxy in
                HStack(spacing: 2) {
                  ForEach(entries.filter { ($0.facts?.bytes ?? 0) > 0 }) { entry in
                    BucketHue(entry.name).color
                      .frame(
                        width: max(3, proxy.size.width * Double(entry.facts!.bytes) / Double(max(total, 1))))
                  }
                }
              }
              .frame(height: 14)
              .clipShape(.capsule)
              .accessibilityHidden(true)
            }
            .padding(.vertical, 6)
          }
        }
        Section {
          ForEach(entries) { entry in
            NavigationLink(value: entry.target) {
              HStack(spacing: 14) {
                BucketTile(bucket: entry.name, size: 38)
                SplitRow {
                  VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name).lineLimit(1).truncationMode(.middle)
                    Text(entry.facts?.line ?? "Tap to measure").font(.subheadline).foregroundStyle(.secondary)
                  }
                } trailing: {
                  if let price = entry.facts?.price {
                    Text(price).monospacedDigit().foregroundStyle(.secondary)
                  }
                }
              }
              .padding(.vertical, 3)
            }
          }
        } footer: {
          Text("Prices are per month, at each service’s public rate for storage alone.")
        }
      }
      .overlay {
        if entries.isEmpty {
          ContentUnavailableView(
            "No buckets to measure", systemImage: "chart.pie",
            description: Text("Buckets of your connections show up here."))
        }
      }
      .navigationTitle("Insights")
      .navigationDestination(for: InsightTarget.self) { InsightsView(target: $0) }
    }
  }

  private func figure(_ value: String, _ caption: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(value)
        .font(.system(.title, design: .rounded, weight: .bold))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
      Text(caption).font(.subheadline).foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
  }

  /// All of it together, when every measured bucket has a price and they share a currency.
  private func price(_ measured: [BucketMeasure]) -> String? {
    guard let currency = measured.first?.currencyCode, measured.allSatisfy({ $0.currencyCode == currency })
    else { return nil }
    return money(measured.compactMap(\.monthlyCost).reduce(0, +), currency)
  }
}

/// What a folder is made of: a map of its contents, the kinds of files and the biggest ones.
struct InsightsView: View {
  let target: InsightTarget
  @Environment(Library.self) private var library
  @State private var scan: StorageScan?
  @State private var failure: S3Failure?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 30) {
        if let failure = failure ?? scan?.failure {
          ProblemView(failure: failure) { Task { await start() } }
        }
        if let scan, scan.summary.objectCount > 0 || !scan.isRunning {
          headline(scan)
          TreemapView(summary: scan.summary, target: target)
          KindLegend(summary: scan.summary)
          #if PRO
            if let cost = scan.summary.cost { CostSections(scan: scan, cost: cost, target: target) }
          #endif
          largest(scan.summary)
        } else if failure == nil, scan?.failure == nil {
          ProgressView("Measuring…").controlSize(.large).frame(maxWidth: .infinity).padding(.top, 220)
        }
      }
      .padding(.horizontal)
      .padding(.bottom, 32)
      .frame(maxWidth: 720)
      .frame(maxWidth: .infinity)
    }
    .navigationTitle(target.location.displayName)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        if scan?.isRunning == true {
          Button("Stop", systemImage: "stop.fill") { scan?.cancel() }
        } else {
          Button("Measure Again", systemImage: "arrow.clockwise") { Task { await start() } }
        }
      }
    }
    .task { if scan == nil { await start() } }
    .onChange(of: scan?.isRunning) { _, running in
      if running == false, let scan { library.record(scan, in: target.profileID) }
    }
  }

  private func start() async {
    failure = nil
    do {
      let source = try await library.app.downloadSource(for: target)
      let scan = StorageScan(
        repository: library.app.repository, source: source, location: target.location,
        pricing: source.profile.pricing)
      self.scan = scan
      scan.start()
    } catch {
      failure = AppModel.failure(for: error)
    }
  }

  private func headline(_ scan: StorageScan) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(scan.summary.totalBytes.formatted(.byteCount(style: .file)))
        .font(.system(size: 46, weight: .bold, design: .rounded))
        .contentTransition(.numericText(value: Double(scan.summary.totalBytes)))
        .animation(.snappy, value: scan.summary.totalBytes)
      HStack(spacing: 8) {
        if scan.isRunning { ProgressView().controlSize(.small) }
        Text(
          countLabel(scan.summary.objectCount, "item")
            + (scan.isPartial && !scan.isRunning ? ", more left uncounted" : "")
        )
        .monospacedDigit()
      }
      .foregroundStyle(.secondary)
    }
    .padding(.top, 8)
  }

  @ViewBuilder private func largest(_ summary: StorageSummary) -> some View {
    if !summary.largest.isEmpty {
      InsightBlock("Biggest files") {
        ForEach(summary.largest.prefix(8)) { object in
          SplitRow {
            VStack(alignment: .leading, spacing: 2) {
              Text(ObjectChanges.name(of: object.key)).lineLimit(1).truncationMode(.middle)
              Text(BrowserRow.folder(of: object.key))
                .font(.footnote).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
          } trailing: {
            Text(object.size.formatted(.byteCount(style: .file))).foregroundStyle(.secondary)
              .monospacedDigit()
          }
          .font(.subheadline)
        }
      }
    }
  }
}

/// A titled card below the map.
struct InsightBlock<Content: View>: View {
  let title: String
  @ViewBuilder let content: Content

  init(_ title: String, @ViewBuilder content: () -> Content) {
    self.title = title
    self.content = content()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(title).font(.title3.weight(.semibold))
      VStack(spacing: 14) { content }
        .padding(18)
        .background(.fill.tertiary, in: .rect(cornerRadius: 22, style: .continuous))
    }
  }
}

/// Text with an amount at the end, or below it when the text is very large.
struct SplitRow<Leading: View, Trailing: View>: View {
  var alignment = VerticalAlignment.center
  @ViewBuilder let leading: Leading
  @ViewBuilder let trailing: Trailing
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    if typeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: 6) {
        leading
        trailing
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    } else {
      HStack(alignment: alignment, spacing: 14) {
        leading
        Spacer(minLength: 2)
        trailing
      }
    }
  }
}

/// A folder's children as tiles sized by what they hold. A folder's tile is split by the kinds of files inside.
private struct TreemapView: View {
  let summary: StorageSummary
  let target: InsightTarget

  /// Smaller children would be specks; together they still count in the total above.
  private static let limit = 24

  var body: some View {
    // Under half a percent, a tile is thinner than its own gap.
    let nodes = Array(
      summary.children.filter {
        $0.bytes > 0 && Double($0.bytes) / Double(max(1, summary.totalBytes)) > 0.006
      }
      .prefix(Self.limit))
    GeometryReader { proxy in
      let frames = Treemap.layout(nodes.map { Double($0.bytes) }, in: CGRect(origin: .zero, size: proxy.size))
      ZStack(alignment: .topLeading) {
        ForEach(Array(nodes.enumerated()), id: \.element.id) { index, node in
          let frame = frames[index].insetBy(dx: 1.5, dy: 1.5)
          if frame.width > 0, frame.height > 0 {
            tile(node, size: frame.size)
              .frame(width: frame.width, height: frame.height)
              .offset(x: frame.minX, y: frame.minY)
          }
        }
      }
    }
    .frame(height: 340)
    .animation(.smooth, value: summary.objectCount)
    .overlay {
      if nodes.isEmpty { RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.fill.tertiary) }
    }
  }

  @ViewBuilder private func tile(_ node: StorageSummary.Node, size: CGSize) -> some View {
    let face = TileFace(node: node, parts: parts(node), size: size)
    if node.isFolder,
      let location = try? S3Location(
        bucket: target.location.bucket, prefix: target.location.prefix + node.name + "/")
    {
      NavigationLink(value: InsightTarget(profileID: target.profileID, location: location)) { face }
        .buttonStyle(.plain)
    } else {
      face
    }
  }

  private func parts(_ node: StorageSummary.Node) -> [(kind: FileKind, bytes: Int64)] {
    guard node.isFolder else { return [(FileKind(node), node.bytes)] }
    var totals: [FileKind: Int64] = [:]
    for (type, bytes) in summary.contents[node.id] ?? [:] {
      totals[FileKind(fileExtension: type), default: 0] += bytes
    }
    return totals.map { (kind: $0.key, bytes: $0.value) }.sorted { $0.bytes > $1.bytes }
  }
}

private struct TileFace: View {
  let node: StorageSummary.Node
  let parts: [(kind: FileKind, bytes: Int64)]
  let size: CGSize

  var body: some View {
    Canvas { context, size in
      let frames = Treemap.layout(parts.map { Double($0.bytes) }, in: CGRect(origin: .zero, size: size))
      for (part, frame) in zip(parts, frames) {
        context.fill(Path(frame), with: .color(part.kind.color))
      }
    }
    .overlay(alignment: .topLeading) {
      if size.width > 64, size.height > 40 {
        VStack(alignment: .leading, spacing: 1) {
          Text(node.name).font(.caption.weight(.semibold)).lineLimit(size.height > 64 ? 2 : 1)
          if size.height > 56 {
            Text(node.bytes.formatted(.byteCount(style: .file))).font(.caption2).opacity(0.9)
          }
        }
        .foregroundStyle(.white)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
          LinearGradient(colors: [.black.opacity(0.32), .clear], startPoint: .top, endPoint: .bottom))
      }
    }
    .clipShape(.rect(cornerRadius: min(12, min(size.width, size.height) / 4), style: .continuous))
    .contentShape(.rect)
    .accessibilityElement()
    .accessibilityLabel("\(node.name), \(node.bytes.formatted(.byteCount(style: .file)))")
  }
}

private struct KindLegend: View {
  let summary: StorageSummary

  var body: some View {
    let kinds = summary.kinds
    let total = Double(max(1, summary.totalBytes))
    VStack(spacing: 12) {
      ForEach(kinds, id: \.kind) { entry in
        HStack(spacing: 12) {
          Image(systemName: entry.kind.symbol)
            .font(.subheadline).foregroundStyle(entry.kind.color).frame(width: 26)
          Text(entry.kind.title)
          Spacer()
          Text(entry.bytes.formatted(.byteCount(style: .file))).foregroundStyle(.secondary)
          Text(share(Double(entry.bytes) / total))
            .frame(width: 48, alignment: .trailing)
        }
        .font(.subheadline)
        .monospacedDigit()
        .accessibilityElement(children: .combine)
      }
    }
  }

  private func share(_ part: Double) -> String {
    let percent = FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0))
    return part < 0.005 ? "<\(0.01.formatted(percent))" : part.formatted(percent)
  }
}
