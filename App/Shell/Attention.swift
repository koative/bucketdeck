import AppKit
import UserNotifications

/// Tells the user about finished work while they are in another app, and shows progress on the Dock icon.
@MainActor
final class Attention: NSObject, UNUserNotificationCenterDelegate {
  override init() {
    super.init()
    UNUserNotificationCenter.current().delegate = self
  }

  /// Without this macOS drops notices while the app is in front. `notify` has already left out the needless ones.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list])
  }

  /// Asks once, when the first thing worth a notification starts.
  func prepare() {
    guard UserDefaults.standard.notifiesWhenDone else { return }
    Task {
      _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }
  }

  /// `always` also notifies while the app is in front, for work started outside its windows.
  func notify(_ title: String, _ body: String, always: Bool = false) {
    guard UserDefaults.standard.notifiesWhenDone, always || !NSApp.isActive else { return }
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
  }

  /// "42%" on the Dock icon; nil removes it.
  func showProgress(_ fraction: Double?) {
    NSApp.dockTile.badgeLabel = fraction?.formatted(.percent.precision(.fractionLength(0)))
  }
}

extension UserDefaults {
  /// On unless the user turned it off.
  @objc dynamic var notifiesWhenDone: Bool { object(forKey: "notifiesWhenDone") as? Bool ?? true }
}
