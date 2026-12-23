import LocalAuthentication
import Observation
import SwiftUI

/// Asks for Face ID, Touch ID or the passcode before showing anything, when the user turned that on.
@MainActor @Observable
final class AppLock {
  private(set) var isLocked = UserDefaults.standard.bool(forKey: AppLock.key)
  static let key = "locksApp"

  /// The question comes up by itself once; whoever cancels it gets the Unlock button instead of the same question.
  @ObservationIgnored private var hasAsked = false
  @ObservationIgnored private var isAsking = false

  func close() {
    // Typing the passcode can send the app to the background too.
    guard !isAsking else { return }
    isLocked = UserDefaults.standard.bool(forKey: Self.key)
    hasAsked = false
  }

  func appeared() async {
    guard !hasAsked else { return }
    await open()
  }

  func open() async {
    guard isLocked, !isAsking else { return }
    (hasAsked, isAsking) = (true, true)
    defer { isAsking = false }
    let context = LAContext()
    // Without a passcode there is nothing to check against; locking the owner out would help nobody.
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
      isLocked = false
      return
    }
    let unlocked = try? await context.evaluatePolicy(
      .deviceOwnerAuthentication, localizedReason: "Unlock Bucketdeck")
    if unlocked == true { isLocked = false }
  }

  /// Asked before the lock is turned on, so nobody enables something this device can't open again, and before it is
  /// turned off, so nobody else does.
  static func confirm(_ reason: String) async -> Bool {
    (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
  }
}

/// Keeps the curtain in a window of its own. Sheets, alerts and share sheets lie above everything in the app's
/// window, so nothing in there could hide them.
struct CurtainWindow: UIViewRepresentable {
  let lock: AppLock
  let covers: Bool
  @AppStorage(AppLock.key) private var locksApp = false

  final class Anchor: UIView {
    var curtain: UIWindow?
    var content: AnyView? { didSet { update() } }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      update()
    }

    private func update() {
      // VoiceOver reads through windows that only look covered.
      window?.accessibilityElementsHidden = content != nil
      guard let content, let scene = window?.windowScene else {
        curtain?.isHidden = true
        return
      }
      let curtain = curtain ?? UIWindow(windowScene: scene)
      self.curtain = curtain
      curtain.windowLevel = .alert + 1
      curtain.rootViewController = curtain.rootViewController ?? UIHostingController(rootView: content)
      (curtain.rootViewController as? UIHostingController<AnyView>)?.rootView = content
      window?.endEditing(true)
      curtain.isHidden = false
    }
  }

  func makeUIView(context: Context) -> Anchor { Anchor() }

  func updateUIView(_ anchor: Anchor, context: Context) {
    let isClosed = lock.isLocked || (covers && locksApp)
    if isClosed != (anchor.content != nil) {
      anchor.content = isClosed ? AnyView(LockCurtain(lock: lock)) : nil
    }
  }
}

/// Hides the app while it is locked, and in the app switcher.
private struct LockCurtain: View {
  let lock: AppLock

  var body: some View {
    ZStack {
      Rectangle().fill(.background)
      VStack(spacing: 28) {
        BucketMark().frame(width: 96, height: 65).foregroundStyle(.tint)
        if lock.isLocked {
          Button("Unlock", systemImage: "lock.open.fill") { Task { await lock.open() } }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
      }
    }
    .ignoresSafeArea()
  }
}
