import AppKit
import Observation

/// Looks for a newer release on GitHub. Runs only when asked, or once a day when the user turned that on; the
/// request carries nothing about the user or their storage.
@MainActor @Observable
final class Updates {
  enum State: Equatable {
    case idle, checking, upToDate
    case available(version: String, page: URL)
    case failed(String)
  }

  private struct Release: Decodable {
    let tagName: String
    let htmlUrl: URL
  }

  static let feed = URL(string: "https://api.github.com/repos/koative/bucketdeck/releases/latest")!

  private(set) var state = State.idle
  let current: String

  init(current: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0") {
    self.current = current
  }

  func checkDaily() async {
    let defaults = UserDefaults.standard
    guard defaults.bool(forKey: "checksForUpdates"),
      Date.now.timeIntervalSince(defaults.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast) > 86_400
    else { return }
    await check()
  }

  func check() async {
    state = .checking
    do {
      let configuration = URLSessionConfiguration.ephemeral
      configuration.timeoutIntervalForRequest = 15
      let (data, response) = try await URLSession(configuration: configuration).data(from: Self.feed)
      guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
      let decoder = JSONDecoder()
      decoder.keyDecodingStrategy = .convertFromSnakeCase
      let release = try decoder.decode(Release.self, from: data)
      UserDefaults.standard.set(Date.now, forKey: "lastUpdateCheck")
      let version = String(release.tagName.trimmingPrefix("v"))
      // The page is opened in the browser, so only one on the project's own site counts.
      state =
        Self.isNewer(version, than: current) && release.htmlUrl.host() == "github.com"
        ? .available(version: version, page: release.htmlUrl) : .upToDate
    } catch {
      state = .failed("Couldn’t reach GitHub to check for updates.")
    }
  }

  nonisolated static func isNewer(_ version: String, than current: String) -> Bool {
    version.compare(current, options: .numeric) == .orderedDescending
  }
}
