import AppIntents
import BucketdeckCore
import BucketdeckS3
import BucketdeckUpdates
import SwiftUI

@main
struct BucketdeckApp: App {
  @NSApplicationDelegateAdaptor private var delegate: AppDelegate
  @State private var model: AppModel
  @State private var browser: BrowserController
  #if PRO
    @State private var pro: ProParts
  #endif
  @State private var updates: Updates

  init() {
    let model = AppModel(
      repository: RoutingRepository(live: SotoS3Repository()),
      profileStore: ProfileStore(fileURL: Self.dataDirectory.appendingPathComponent("profiles.json")),
      credentialStore: KeychainCredentialStore()
    )
    let attention = Attention()
    let browser = BrowserController(model: model)
    browser.attention = attention
    _model = State(initialValue: model)
    _browser = State(initialValue: browser)
    let updates = Updates()
    _updates = State(initialValue: updates)
    AppDependencyManager.shared.add(dependency: model)
    #if PRO
      let pro = ProParts(model: model, attention: attention, dataDirectory: Self.dataDirectory)
      browser.pro = pro.store
      _pro = State(initialValue: pro)
      delegate.keepsRunning = { pro.keepsRunning }
    #endif
    delegate.isWorking = {
      #if PRO
        if pro.isWorking { return true }
      #endif
      return browser.transfers.contains(where: \.isRunning) || !FolderSync.running.isEmpty
    }
    delegate.onLaunch = {
      // Tests run inside the app; they start what they need themselves.
      guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
      #if PRO
        pro.launch()
      #endif
      updates.start()
    }
  }

  var body: some Scene {
    Window("Bucketdeck", id: "main") {
      ContentView(model: model, browser: browser)
        .environment(model)
        #if PRO
          .modifier(ProSheets(browser: browser, pro: pro.store))
        #endif
        // Sidebar + content + inspector side by side.
        .frame(minWidth: 960, minHeight: 560)
    }
    .commands { BrowserCommands(model: model, browser: browser, updates: updates) }

    WindowGroup("Storage Overview", id: "storage-overview", for: InsightTarget.self) { $target in
      if let target {
        StorageOverviewView(model: model, target: target)
          .environment(model)
          #if PRO
            .environment(pro.store)
          #endif
      }
    }
    .defaultSize(width: 980, height: 720)
    // s3:// links go to the browser window, never to a new window here.
    .handlesExternalEvents(matching: [])

    WindowGroup("Compare with Local Folder", id: "backup-verify", for: InsightTarget.self) { $target in
      if let target {
        BackupVerifyView(model: model, target: target)
          .environment(model)
          // Below this the header and status toggles crowd each other.
          .frame(minWidth: 720, minHeight: 480)
      }
    }
    .defaultSize(width: 900, height: 640)
    .handlesExternalEvents(matching: [])

    #if PRO
      Window("Backups", id: "backups") {
        BackupsView(backups: pro.backups, pro: pro.store)
          .frame(minWidth: 560, minHeight: 400)
      }
      .defaultSize(width: 680, height: 560)
      .handlesExternalEvents(matching: [])
    #endif

    Settings {
      SettingsView(updates: updates)
        #if PRO
          .environment(pro.store)
          .environment(pro.quickShare)
        #endif
    }
  }

  /// Still the OpenBucket folder: renaming it is part of the planned bundle ID change, which moves user data once.
  private static var dataDirectory: URL {
    #if DEBUG
      // Lets a development build run beside the user's own copy without touching its connections.
      if let path = ProcessInfo.processInfo.environment["BUCKETDECK_DATA_DIRECTORY"] {
        return URL(filePath: path, directoryHint: .isDirectory)
      }
    #endif
    return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("OpenBucket", isDirectory: true)
  }
}
