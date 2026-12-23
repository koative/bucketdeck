import UIKit

/// Asks what to do about a file that already exists. It is shown above whatever is open, sheets included, since the
/// upload asking may have been started somewhere else.
@MainActor
enum ConflictAlert {
  /// Nil means stop. `more` counts the other files that exist too; nil when that isn't known yet.
  static func ask(_ name: String, more: Int?) async -> ConflictAnswer? {
    while true {
      guard !Task.isCancelled else { return nil }
      if let presenter { return await ask(name, more: more, over: presenter) }
      try? await Task.sleep(for: .milliseconds(200))
    }
  }

  /// The topmost screen, once nothing is on its way in or out.
  private static var presenter: UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    var top = scene?.windows.first { $0.windowLevel == .normal }?.rootViewController
    while let next = top?.presentedViewController { top = next }
    guard let top, !(top is UIAlertController), !top.isBeingDismissed, !top.isBeingPresented else {
      return nil
    }
    return top
  }

  private static func ask(
    _ name: String, more: Int?, over presenter: UIViewController
  ) async -> ConflictAnswer? {
    let alert = UIAlertController(title: "“\(name)” already exists", message: nil, preferredStyle: .alert)
    if let more, more > 0 { alert.message = "\(countLabel(more, "more item")) already there." }
    let (answers, send) = AsyncStream<ConflictAnswer?>.makeStream()
    func add(_ title: String, _ style: UIAlertAction.Style, _ answer: ConflictAnswer?) {
      alert.addAction(UIAlertAction(title: title, style: style) { _ in send.yield(answer) })
    }
    add("Keep Both", .default, (.keepBoth, false))
    add("Replace", .destructive, (.replace, false))
    add("Skip", .default, (.skip, false))
    if more != 0 {
      add("Keep Both for All", .default, (.keepBoth, true))
      add("Replace All", .destructive, (.replace, true))
      add("Skip All", .default, (.skip, true))
    }
    add("Cancel", .cancel, nil)
    presenter.present(alert, animated: true)
    // The alert goes without an answer when the screen below it does. A button's answer comes well within a second.
    let watch = Task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(500))
        guard alert.presentingViewController == nil else { continue }
        try? await Task.sleep(for: .seconds(1))
        send.yield(nil)
      }
    }
    defer { watch.cancel() }
    for await answer in answers { return answer }
    // The job was stopped.
    alert.dismiss(animated: true)
    return nil
  }
}
