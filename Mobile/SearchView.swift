import BucketdeckCore
import SwiftUI

/// Finds files anywhere in a bucket by part of their name or folder.
struct SearchView: View {
  @Environment(Library.self) private var library
  @Environment(TransferCenter.self) private var transfers
  @AppStorage("searchBucket") private var bucketID = ""
  @State private var query = ""
  @State private var search: DeepSearch?
  @State private var source: AppModel.DownloadSource?
  @State private var failure: S3Failure?
  @State private var kind: FileKind?
  @State private var preview: Start?
  @State private var shown: BrowserRow.ID?
  /// Moves when files changed; the results are then looked up again, but never under an open preview.
  @State private var round = 0
  @Namespace private var zoom

  private struct Start: Identifiable, Hashable { let id: BrowserRow.ID }

  private struct Place: Identifiable, Equatable {
    let target: InsightTarget
    let connection: String
    var id: String { "\(target.profileID)/\(target.location.bucket)" }
  }

  private var places: [Place] {
    library.app.profiles.flatMap { profile in
      library.names(profile).compactMap { name in
        library.home(name, in: profile).map { Place(target: $0, connection: profile.name) }
      }
    }
  }

  private var place: Place? { places.first { $0.id == bucketID } ?? places.first }

  var body: some View {
    let rows = (search?.results ?? []).filter { !ObjectChanges.isMarker($0.key) }
      .map { BrowserRow(object: $0, parentPrefix: BrowserRow.folder(of: $0.key)) }
    NavigationStack {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          controls.padding(.bottom, 12)
          if search == nil, failure == nil { shelves }
          if let failure = failure ?? search?.failure { ProblemView(failure: failure).padding(.horizontal) }
          if kind == .image || kind == .video {
            LazyVGrid(columns: GalleryCell.columns, spacing: 2) {
              ForEach(rows) { row in
                Button {
                  open(row)
                } label: {
                  GalleryCell(row: row, source: source)
                }
                .buttonStyle(.plain)
                .matchedTransitionSource(id: row.id, in: zoom)
              }
            }
          } else {
            ForEach(rows) { row in
              Button {
                open(row)
              } label: {
                FileRow(row: row, source: source, detail: folder(row))
                  .padding(.horizontal)
                  .contentShape(.rect)
              }
              .buttonStyle(.plain)
              .matchedTransitionSource(id: row.id, in: zoom)
              Divider().padding(.leading, 74)
            }
          }
          if let search, search.isRunning || search.truncated {
            HStack(spacing: 10) {
              if search.isRunning { ProgressView() }
              Text(
                search.isRunning
                  ? "Looked at \(countLabel(search.scanned, "file"))…"
                  : "Stopped after \(countLabel(search.scanned, "file")). A longer name finds less."
              )
              .monospacedDigit()
            }
            .font(.subheadline).foregroundStyle(.secondary).padding()
          }
        }
      }
      .overlay {
        if let search, !search.isRunning, rows.isEmpty, search.failure == nil {
          if let kind {
            ContentUnavailableView(
              "No \(kind.title.lowercased()) found", systemImage: kind.symbol,
              description: Text(
                query.isEmpty
                  ? "There are none in “\(search.location.bucket)”."
                  : "None in “\(search.location.bucket)” match “\(query)”."))
          } else {
            ContentUnavailableView.search(text: query)
          }
        }
      }
      .navigationTitle("Search")
      .navigationDestination(item: $preview) { start in
        if let source, let place {
          PreviewPager(rows: rows, start: start.id, source: source, target: place.target, shown: $shown)
            .navigationTransition(.zoom(sourceID: shown ?? start.id, in: zoom))
        }
      }
    }
    .searchable(
      text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or folder"
    )
    .autocorrectionDisabled()
    .textInputAutocapitalization(.never)
    .task(id: [query, kind?.title ?? "", place?.id ?? "", "\(round)"]) { await run() }
    .onChange(of: preview == nil ? transfers.changes : round) { _, changes in
      if preview == nil { round = changes }
    }
  }

  private func run() async {
    search?.cancel()
    failure = nil
    guard query.count >= 2 || kind != nil, let place else {
      search = nil
      return
    }
    // Each search lists the bucket again, so it waits until typing pauses.
    if !query.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
    guard !Task.isCancelled else { return }
    do {
      let source = try await library.app.downloadSource(for: place.target)
      guard !Task.isCancelled else { return }
      self.source = source
      let search = DeepSearch(
        repository: library.app.repository, source: source, location: place.target.location)
      self.search = search
      search.run(query: query, kind: kind)
    } catch {
      failure = AppModel.failure(for: error)
    }
  }

  private func open(_ row: BrowserRow) {
    shown = row.id
    preview = Start(id: row.id)
  }

  private func folder(_ row: BrowserRow) -> String {
    let folder = BrowserRow.folder(of: row.fullKey)
    return folder.isEmpty ? "top level" : String(folder.dropLast())
  }

  /// Where to look and what for.
  private var controls: some View {
    ScrollView(.horizontal) {
      GlassEffectContainer(spacing: 8) {
        HStack(spacing: 8) {
          Menu {
            Picker("Bucket", selection: Binding(get: { place?.id ?? "" }, set: { bucketID = $0 })) {
              ForEach(places) { Text($0.target.location.bucket).tag($0.id) }
            }
          } label: {
            HStack(spacing: 7) {
              if let place { BucketTile(bucket: place.target.location.bucket) }
              Text(place?.target.location.bucket ?? "No buckets")
              Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)).foregroundStyle(
                .secondary)
            }
            .chip()
          }
          .disabled(places.isEmpty)
          if let kind {
            Button {
              withAnimation(.snappy) { self.kind = nil }
            } label: {
              HStack(spacing: 7) {
                Image(systemName: kind.symbol)
                Text(kind.title)
                Image(systemName: "xmark").font(.caption2.weight(.bold))
              }
              .foregroundStyle(.white)
              .chip(tint: kind.color)
            }
            .accessibilityLabel("Only \(kind.title.lowercased())")
            .accessibilityHint("Removes the filter")
          }
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal)
    }
    .scrollIndicators(.hidden)
    .scrollClipDisabled()
  }

  /// Every file of one kind, a tap away, before anything is typed.
  private var shelves: some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 12)], spacing: 12) {
      ForEach(FileKind.allCases.filter { $0 != .folder }, id: \.self) { kind in
        Button {
          withAnimation(.snappy) { self.kind = kind }
        } label: {
          Text(kind.title)
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .padding(16)
            .background(alignment: .bottomTrailing) {
              Image(systemName: kind.symbol)
                .font(.system(size: 62, weight: .semibold))
                .foregroundStyle(.white.opacity(0.34))
                .rotationEffect(.degrees(-12))
                .offset(x: 8, y: 8)
            }
            .background(kind.color.gradient)
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(place == nil)
        .accessibilityHint("Finds every file of this kind")
      }
    }
    .padding(.horizontal)
  }
}

extension View {
  fileprivate func chip(tint: Color? = nil) -> some View {
    font(.subheadline.weight(.medium)).lineLimit(1)
      .padding(.horizontal, 14).frame(minHeight: 44)
      .glassEffect(.regular.tint(tint).interactive())
  }
}
