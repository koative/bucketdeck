import Combine
import Foundation
import Observation
import Sparkle

/// Finds, downloads and installs new versions with Sparkle, from the feed in Info.plist. Sparkle asks before it
/// looks on its own, and the requests carry nothing about the user or their storage.
@MainActor @Observable
public final class Updates {
  /// Look for a new version once a day.
  public var checksDaily = false {
    didSet {
      if updater.automaticallyChecksForUpdates != checksDaily {
        updater.automaticallyChecksForUpdates = checksDaily
      }
    }
  }
  /// Install what the daily check finds when the app quits, without asking.
  public var installsOnQuit = false {
    didSet {
      if updater.automaticallyDownloadsUpdates != installsOnQuit {
        updater.automaticallyDownloadsUpdates = installsOnQuit
      }
    }
  }
  public private(set) var canCheck = false

  @ObservationIgnored private let controller = SPUStandardUpdaterController(
    startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
  @ObservationIgnored private var watching: Set<AnyCancellable> = []
  private var updater: SPUUpdater { controller.updater }

  public init() {}

  public func start() {
    // Versions before 0.4.2 kept the choice themselves.
    let defaults = UserDefaults.standard
    if let choice = defaults.object(forKey: "checksForUpdates") as? Bool {
      updater.automaticallyChecksForUpdates = choice
      defaults.removeObject(forKey: "checksForUpdates")
    }
    controller.startUpdater()
    // Sparkle's own windows change these too.
    updater.publisher(for: \.automaticallyChecksForUpdates).sink { [weak self] in self?.checksDaily = $0 }
      .store(in: &watching)
    updater.publisher(for: \.automaticallyDownloadsUpdates).sink { [weak self] in self?.installsOnQuit = $0 }
      .store(in: &watching)
    updater.publisher(for: \.canCheckForUpdates).sink { [weak self] in self?.canCheck = $0 }.store(
      in: &watching)
  }

  public func check() { controller.checkForUpdates(nil) }
}
