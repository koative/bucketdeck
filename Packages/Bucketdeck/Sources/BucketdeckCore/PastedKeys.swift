import Foundation

/// Access keys found in text copied from anywhere: a credentials file, a .env file, JSON from a command line tool, or
/// a service's web page.
public struct PastedKeys: Equatable, Sendable {
  public var accessKeyID: String
  public var secretAccessKey: String
  public var sessionToken: String?
  public var endpoint: String?
  public var region: String?

  public init?(_ text: String) {
    func value(_ name: String, _ pattern: String) -> String? {
      // The name, then up to a few characters of quotes, colon, equals sign or line break.
      let regex = try? NSRegularExpression(
        pattern: "(?i)\(name)[\"']?\\s*[:=]?\\s*[\"']?(\(pattern))")
      let whole = NSRange(text.startIndex..., in: text)
      return regex?.firstMatch(in: text, range: whole)
        .flatMap { Range($0.range(at: 1), in: text) }.map { String(text[$0]) }
    }
    let lines = text.split(whereSeparator: \.isWhitespace).map(String.init)
    let isKey = { (part: String) in
      part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "/+=_-".contains($0)) }
    }
    if let id = value("access[_ -]?key[_ -]?id", "[A-Za-z0-9_-]{8,128}"),
      let secret = value("secret[_ -]?(?:access[_ -]?)?key", "[A-Za-z0-9/+=_-]{8,}")
    {
      (accessKeyID, secretAccessKey) = (id, secret)
    } else if lines.count == 2, lines.allSatisfy(isKey), lines[0].count >= 8, lines[1].count > lines[0].count
    {
      // Just the two values, one after the other.
      (accessKeyID, secretAccessKey) = (lines[0], lines[1])
    } else {
      return nil
    }
    sessionToken = value("session[_ -]?token", "[A-Za-z0-9/+=_-]{16,}")
    endpoint = value("endpoint[a-z0-9_ -]*", "https?://[^\\s\"',]+")
    region = value("region", "[a-z0-9-]{4,}")
  }
}
