import BucketdeckCore
import SwiftUI
import WebKit

struct MobileSettings: View {
  @Environment(\.dismiss) private var dismiss
  @AppStorage("showsPreviews") private var showsPreviews = true
  @AppStorage(AppLock.key) private var locksApp = false

  var body: some View {
    NavigationStack {
      Form {
        #if PRO
          ProSection()
        #endif
        Section {
          Toggle("Show previews", isOn: $showsPreviews)
        } footer: {
          Text("Downloads small images and videos to draw their thumbnails.")
        }
        Section {
          Toggle(
            "Lock Bucketdeck",
            isOn: Binding(get: { locksApp }) { on in
              Task {
                if await AppLock.confirm(on ? "Turn on the lock" : "Turn off the lock") { locksApp = on }
              }
            })
        } footer: {
          Text("Asks for Face ID, Touch ID or your passcode when you come back to the app.")
        }
        Section {
          Link("Help and contact", destination: URL(string: "https://bucketdeck.com/support/")!)
          Link("Privacy", destination: URL(string: "https://bucketdeck.com/privacy/")!)
          Link("Source code", destination: URL(string: "https://github.com/koative/bucketdeck")!)
          NavigationLink("Open-source licenses") {
            WebView(url: Bundle.main.url(forResource: "Credits", withExtension: "html"))
              .navigationTitle("Licenses")
              .navigationBarTitleDisplayMode(.inline)
          }
          LabeledContent(
            "Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
        } footer: {
          Text(
            "No account, no tracking. Your files travel between this device and your storage, and nowhere else."
          )
        }
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
      }
    }
  }
}
