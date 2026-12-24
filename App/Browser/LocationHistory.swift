import BucketdeckCore

/// Back/Forward over visited locations. An entry is committed only once its location has loaded.
struct LocationHistory {
  private(set) var locations: [S3Location] = []
  private(set) var index = -1
  private var pending: Int?

  var canGoBack: Bool { index > 0 }
  var canGoForward: Bool { index + 1 < locations.count }

  mutating func back() -> S3Location? { step(-1) }
  mutating func forward() -> S3Location? { step(1) }

  mutating func visit(_ location: S3Location?) {
    defer { pending = nil }
    guard let location else {
      locations = []
      index = -1
      return
    }
    if let pending, locations[pending] == location {
      index = pending
      return
    }
    if locations.indices.contains(index), locations[index] == location { return }
    locations.removeSubrange((index + 1)...)
    locations.append(location)
    index += 1
  }

  /// Steps from a still-loading Back/Forward target, so repeated presses keep going.
  private mutating func step(_ offset: Int) -> S3Location? {
    let target = (pending ?? index) + offset
    guard locations.indices.contains(target) else { return nil }
    pending = target
    return locations[target]
  }
}
