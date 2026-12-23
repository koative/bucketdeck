import Testing

@testable import BucketdeckCore

@Test(arguments: [
  "[default]\naws_access_key_id = AKIAEXAMPLE12345\naws_secret_access_key = abc/DEF+ghi0123456789\nregion = eu-west-1",
  "export AWS_ACCESS_KEY_ID=\"AKIAEXAMPLE12345\"\nexport AWS_SECRET_ACCESS_KEY=\"abc/DEF+ghi0123456789\"\nAWS_REGION=eu-west-1",
  "{\"AccessKeyId\": \"AKIAEXAMPLE12345\", \"SecretAccessKey\": \"abc/DEF+ghi0123456789\", \"Region\": \"eu-west-1\"}",
  "Access Key ID\nAKIAEXAMPLE12345\n\nSecret Access Key\nabc/DEF+ghi0123456789\nRegion: eu-west-1",
])
func findsKeysInCommonFormats(text: String) throws {
  let keys = try #require(PastedKeys(text))
  #expect(keys.accessKeyID == "AKIAEXAMPLE12345")
  #expect(keys.secretAccessKey == "abc/DEF+ghi0123456789")
  #expect(keys.region == "eu-west-1")
  #expect(keys.sessionToken == nil)
}

@Test func findsBareKeysAndExtras() throws {
  let bare = try #require(PastedKeys("AKIAEXAMPLE12345\nabc/DEF+ghi0123456789\n"))
  #expect(bare.accessKeyID == "AKIAEXAMPLE12345" && bare.secretAccessKey == "abc/DEF+ghi0123456789")
  let full = try #require(
    PastedKeys(
      "access_key_id=abcdefgh1234\nsecret_access_key=0123456789abcdef0123\nsession_token=FwoGZXIvYXdzEBYaDH1234\nendpoint_url=https://x.r2.cloudflarestorage.com"
    ))
  #expect(full.endpoint == "https://x.r2.cloudflarestorage.com")
  #expect(full.sessionToken == "FwoGZXIvYXdzEBYaDH1234")
}

@Test(arguments: ["", "hello world", "https://example.com/a b", "AKIAEXAMPLE12345"])
func ignoresOtherText(text: String) { #expect(PastedKeys(text) == nil) }
