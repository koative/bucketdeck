import AppIntents
import BucketdeckCore
import Foundation

/// Link lifetimes offered by the Share Link sheet and Copy Share Link.
enum ShareLinkExpiry: Int, AppEnum {
  case fifteenMinutes = 900
  case hour = 3600
  case day = 86_400
  case week = 604_800

  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Link Expiry"
  static let caseDisplayRepresentations: [ShareLinkExpiry: DisplayRepresentation] = [
    .fifteenMinutes: "15 minutes", .hour: "1 hour", .day: "1 day", .week: "7 days",
  ]

  var title: LocalizedStringResource {
    Self.caseDisplayRepresentations[self]?.title ?? "\(rawValue) seconds"
  }

  /// Seconds a link signed with `credentials` lives, and why it may stop working sooner.
  /// Nil when the credentials expire within a minute.
  func lifetime(signedWith credentials: S3Credentials, now: Date = .now)
    -> (seconds: TimeInterval, warning: String?)?
  {
    let requested = TimeInterval(rawValue)
    guard let expiration = credentials.expiration else {
      // Session tokens without a known expiry (pasted keys, static profiles) can end at any time.
      let warning = "This link may stop working earlier because it was signed with temporary credentials."
      return (requested, credentials.sessionToken == nil ? nil : warning)
    }
    let remaining = expiration.timeIntervalSince(now).rounded(.down)
    if remaining >= requested { return (requested, nil) }
    guard remaining >= 60 else { return nil }
    return (remaining, "This link expires early, when the temporary credentials it was signed with do.")
  }
}
