import BucketdeckCore
import SwiftUI

struct RootView: View {
  enum Page: Hashable {
    case buckets, insights, search
    case folder(InsightTarget)
  }

  @Environment(Library.self) private var library
  @Environment(TransferCenter.self) private var transfers
  @Environment(\.horizontalSizeClass) private var width
  @State private var page = Page.buckets
  @State private var path: [InsightTarget] = []
  @State private var showsTransfers = false
  /// Files another app sent here, waiting for a folder.
  @State private var incoming: [URL] = []

  var body: some View {
    Group {
      if !library.isReady {
        Color.clear
      } else if library.app.profiles.isEmpty {
        WelcomeView()
      } else {
        pages
      }
    }
    .animation(.smooth, value: library.app.profiles.isEmpty)
    .task { await library.start() }
    .onOpenURL { url in if url.isFileURL { incoming.append(url) } else { Task { await open(url) } } }
    .onChange(of: library.requested, initial: true) {
      guard let target = library.requested else { return }
      library.requested = nil
      page = .buckets
      path = [target]
    }
    .onChange(of: library.app.profiles) { FavoritesIndex.update(library.app.profiles) }
    .sheet(isPresented: Binding(get: { !incoming.isEmpty }, set: { if !$0 { discardIncoming() } })) {
      UploadSheet(files: $incoming)
    }
    .sheet(isPresented: $showsTransfers) { TransfersView() }
  }

  private var pages: some View {
    TabView(selection: $page) {
      Tab("Buckets", systemImage: "square.stack.fill", value: Page.buckets) { DeckView(path: $path) }
      Tab("Insights", systemImage: "chart.pie.fill", value: Page.insights) { InsightsHome() }
      Tab(value: Page.search, role: .search) { SearchView() }
      if width == .regular {
        ForEach(library.app.profiles) { profile in
          TabSection(profile.name) {
            ForEach(library.places(profile), id: \.self) { place in
              Tab(
                place.location.displayName,
                systemImage: place.location.prefix.isEmpty ? "shippingbox" : "folder",
                value: Page.folder(place)
              ) {
                NavigationStack {
                  FolderView(target: place, app: library.app)
                    .navigationDestination(for: InsightTarget.self) {
                      FolderView(target: $0, app: library.app)
                    }
                }
              }
            }
          }
          .tabPlacement(.sidebarOnly)
        }
      }
    }
    .tabBarMinimizeBehavior(.onScrollDown)
    .tabViewStyle(.sidebarAdaptable)
    .tabViewBottomAccessory(isEnabled: transfers.featured != nil) {
      if let job = transfers.featured { TransferPill(job: job) { showsTransfers = true } }
    }
    .sensoryFeedback(trigger: transfers.changes) { _, _ in
      if case .failed = transfers.jobs.first(where: { $0.state != .running })?.state {
        .error
      } else {
        .success
      }
    }
  }

  private func discardIncoming() {
    TransferCenter.removeCopies(incoming)
    incoming = []
  }

  /// s3:// links from other apps open their folder.
  private func open(_ url: URL) async {
    guard let location = S3Location(link: url.absoluteString) else { return }
    // The link may be what launched the app.
    await library.start()
    let owner = library.app.profiles.first { library.names($0).contains(location.bucket) }
    guard let profile = owner ?? library.app.profile(forBucket: location.bucket) else { return }
    let folder = location.prefix.isEmpty || location.prefix.hasSuffix("/") ? location : location.parent
    page = .buckets
    path = folder.map { [InsightTarget(profileID: profile.id, location: $0)] } ?? []
  }
}

/// The first screen: what this is, and two ways in.
struct WelcomeView: View {
  @Environment(Library.self) private var library
  @State private var addsConnection = false
  @State private var problem: String?

  var body: some View {
    VStack(spacing: 0) {
      BucketScene().padding(.top, 24)
      VStack(spacing: 12) {
        Text("Your buckets, in hand.")
          .font(.largeTitle.bold())
          .multilineTextAlignment(.center)
        Text(
          "Browse, preview and share files in Amazon S3, Cloudflare R2, MinIO and other S3\u{2011}compatible storage."
        )
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
      }
      .padding(.horizontal, 28)
      VStack(spacing: 12) {
        Button {
          addsConnection = true
        } label: {
          Text("Add Connection").frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        Button {
          Task {
            do {
              try await library.app.openSamples()
              await library.refresh()
            } catch { problem = AppModel.failure(for: error).message }
          }
        } label: {
          Text("Explore Sample Files").frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        Text(problem ?? "The samples stay on this device and need no account.")
          .font(.footnote)
          .foregroundStyle(problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
          .multilineTextAlignment(.center)
      }
      .controlSize(.extraLarge)
      .padding(28)
      .frame(maxWidth: 460)
    }
    .frame(maxWidth: .infinity)
    .background {
      LinearGradient(
        colors: [BucketHue.blue.color.opacity(0.22), .clear], startPoint: .top, endPoint: .center
      )
      .ignoresSafeArea()
    }
    .sheet(isPresented: $addsConnection) { ConnectionForm(profile: nil) }
  }
}
