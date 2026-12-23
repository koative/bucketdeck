import BucketdeckCore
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
  let updates: Updates
  @AppStorage("showsPreviews") private var showsPreviews = true
  @AppStorage("notifiesWhenDone") private var notifies = true
  @AppStorage("checksForUpdates") private var checksForUpdates = false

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
        Toggle(isOn: $checksForUpdates) {
          Text("Check for updates once a day")
          Text("Asks GitHub for the latest version. Nothing about you or your storage is sent.")
        }
        HStack {
          UpdateStatus(updates: updates)
          Spacer()
          Button("Check Now") { Task { await updates.check() } }
            .disabled(updates.state == .checking)
        }
      }
    }
    .formStyle(.grouped)
    .fixedSize(horizontal: false, vertical: true)
  }
}

struct UpdateStatus: View {
  let updates: Updates

  var body: some View {
    switch updates.state {
    case .idle: Text("Version \(updates.current)").foregroundStyle(.secondary)
    case .checking: Text("Checking…").foregroundStyle(.secondary)
    case .upToDate: Text("Version \(updates.current) is the latest.").foregroundStyle(.secondary)
    case .available(let version, let page): Link("Version \(version) is available", destination: page)
    case .failed(let message): Text(message).foregroundStyle(.secondary)
    }
  }
}
