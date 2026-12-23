import AppKit

/// AppKit entry points SwiftUI has no scene for: staying open without windows and starting at login.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  /// Set by the app before launch finishes.
  var onLaunch: (() -> Void)?
  var keepsRunning: (() -> Bool)?
  /// Files are being copied right now.
  var isWorking: (() -> Bool)?
  /// Replaced in tests.
  var confirmQuit = AppDelegate.askToQuit

  func applicationDidFinishLaunching(_ notification: Notification) {
    onLaunch?()
    // Opened by macOS at login rather than by the user, so without a window in their way.
    let event = NSAppleEventManager.shared().currentAppleEvent
    if event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem,
      keepsRunning?() == true
    {
      DispatchQueue.main.async { for window in NSApp.windows where window.canBecomeMain { window.close() } }
    }
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    keepsRunning?() != true && isWorking?() != true
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    isWorking?() == true && !confirmQuit() ? .terminateCancel : .terminateNow
  }

  private static func askToQuit() -> Bool {
    let alert = NSAlert()
    alert.messageText = "Bucketdeck is still copying files"
    alert.informativeText = "If you quit now, the rest won’t be copied. Files that already arrived stay."
    alert.addButton(withTitle: "Keep Going")
    alert.addButton(withTitle: "Quit Anyway")
    NSApp.activate()
    return alert.runModal() == .alertSecondButtonReturn
  }
}
