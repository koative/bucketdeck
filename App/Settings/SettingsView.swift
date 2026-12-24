import BucketdeckCore
import BucketdeckUpdates
import SwiftUI

enum SettingsTab: String {
  case general
  #if PRO
    case quickShare, pro
  #endif
  static let key = "settingsTab"
}

struct SettingsView: View {
  let updates: Updates
  @AppStorage(SettingsTab.key) private var tab = SettingsTab.general

  var body: some View {
    TabView(selection: $tab) {
      Tab("General", systemImage: "gearshape", value: SettingsTab.general) {
        GeneralSettings(updates: updates)
      }
      #if PRO
        Tab("Quick Share", systemImage: "menubar.arrow.up.rectangle", value: SettingsTab.quickShare) {
          QuickShareSettingsView()
        }
        Tab("Pro", systemImage: "star.circle", value: SettingsTab.pro) { ProSettings() }
      #endif
    }
    .frame(width: 560)
  }
}

private struct GeneralSettings: View {
  @Bindable var updates: Updates
  @AppStorage("showsPreviews") private var showsPreviews = true
  @AppStorage("notifiesWhenDone") private var notifies = true
  private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

  var body: some View {
    Form {
      #if PRO
        LoginItemSection()
      #endif
      Section {
        Toggle(isOn: $showsPreviews) {
          Text("Show previews")
          Text("Downloads small images and videos to draw their thumbnails.")
        }
        Toggle(isOn: $notifies) {
          Text("Notify me when transfers finish")
          Text("Only while you are in another app.")
        }
      }
      Section {
        Toggle(isOn: $updates.checksDaily) {
          Text("Check for updates once a day")
          Text("Asks GitHub for the latest version. Nothing about you or your storage is sent.")
        }
        Toggle(isOn: $updates.installsOnQuit) {
          Text("Install updates automatically")
          Text("They download in the background and install when you quit Bucketdeck.")
        }
        .disabled(!updates.checksDaily)
        LabeledContent("Version \(version)") {
          Button("Check Now") { updates.check() }
            .disabled(!updates.canCheck)
        }
      }
    }
    .formStyle(.grouped)
    .fixedSize(horizontal: false, vertical: true)
  }
}
