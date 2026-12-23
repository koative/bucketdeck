import AppIntents
import BucketdeckCore
import BucketdeckS3
import SwiftUI

@main
struct MobileApp: App {
  @State private var library: Library
  @State private var transfers: TransferCenter
  @State private var lock = AppLock()
  @Environment(\.scenePhase) private var phase

  init() {
    // Copies made for sharing, previews and uploads that the last run didn't get to remove.
    let leftovers = try? FileManager.default.contentsOfDirectory(
      at: .temporaryDirectory, includingPropertiesForKeys: nil)
    for file in leftovers ?? [] where file.lastPathComponent.hasPrefix("Bucketdeck-") {
      try? FileManager.default.removeItem(at: file)
    }
    let app = AppModel(
      repository: RoutingRepository(live: SotoS3Repository()),
      profileStore: ProfileStore(
        fileURL: URL.applicationSupportDirectory.appending(path: "Bucketdeck/profiles.json")),
      credentialStore: KeychainCredentialStore(service: "com.bucketdeck.credentials"))
    let library = Library(app: app)
    _library = State(initialValue: library)
    AppDependencyManager.shared.add(dependency: app)
    AppDependencyManager.shared.add(dependency: library)
    _transfers = State(initialValue: TransferCenter(app: app))
  }

  var body: some Scene {
    WindowGroup {
      RootView()
        #if PRO
          .modifier(ProAccess())
        #endif
        .environment(library)
        .environment(library.app)
        .environment(transfers)
        .background { CurtainWindow(lock: lock, covers: phase != .active) }
        .onChange(of: phase) { _, phase in
          if phase == .background { lock.close() }
          if phase == .active { Task { await lock.appeared() } }
        }
    }
  }
}
