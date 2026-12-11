import Foundation
import Testing

@testable import AgentMeterCore

@Suite struct ClaudeProviderTests {
  let clock = TestClock()
  let home: URL

  init() throws {
    home = try temporaryHome()
  }

  func credentials(expiresIn seconds: TimeInterval) -> Data {
    let expiresAt = Int((clock.now.timeIntervalSince1970 + seconds) * 1000)
    return Data(
      """
      {"claudeAiOauth": {"accessToken": "test-token", "expiresAt": \(expiresAt),
       "subscriptionType": "max", "rateLimitTier": "default_claude_max_20x"}}
      """.utf8)
  }

  func provider(_ http: StubHTTP, keychain: StubKeychain? = nil) -> ClaudeProvider {
    let keychain =
      keychain
      ?? StubKeychain(items: [ClaudeProvider.keychainService: credentials(expiresIn: 3600)])
    let clock = clock
    return ClaudeProvider(keychain: keychain, http: http, home: home, now: { clock.now })
  }

  func failure(_ provider: ClaudeProvider) async -> ProviderError? {
    do {
      _ = try await provider.fetch()
      return nil
    } catch {
      return error
    }
  }

  @Test func readsLimitsWithTheKeychainToken() async throws {
    let profile =
      #"{"oauthAccount": {"planDisplayName": "Ultra", "emailAddress": "user@example.com"}}"#
    try Data(profile.utf8).write(to: home.appending(path: ".claude.json"))
    let http = StubHTTP(HTTPResponse(status: 200, body: try fixture("claude")))

    let record = try await provider(http).fetch()

    #expect(record.plan == "Ultra")
    #expect(record.account == "user@example.com")
    #expect(record.windows.count == 2)
    #expect(record.fetchedAt == clock.now)
    let request = try #require(await http.requests.first)
    #expect(request.url == ClaudeProvider.endpoint)
    #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
    #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "oauth-2025-04-20")
  }

  @Test func namesThePlanFromTheTierWithoutAProfile() async throws {
    let http = StubHTTP(HTTPResponse(status: 200, body: try fixture("claude")))

    #expect(try await provider(http).fetch().plan == "Max 20x")
  }

  @Test func pausesWithoutACallWhenTheTokenExpired() async {
    let http = StubHTTP(HTTPResponse(status: 200))
    let keychain = StubKeychain(items: [ClaudeProvider.keychainService: credentials(expiresIn: -60)]
    )

    let error = await failure(provider(http, keychain: keychain))

    guard case .failed(let reason) = error else {
      Issue.record("expected .failed, got \(String(describing: error))")
      return
    }
    #expect(reason.contains("paused"))
    #expect(await http.requests.isEmpty)
  }

  @Test func reportsARefusedSignIn() async {
    let error = await failure(provider(StubHTTP(HTTPResponse(status: 401))))

    guard case .signedOut = error else {
      Issue.record("expected .signedOut, got \(String(describing: error))")
      return
    }
  }

  @Test func passesOnRetryAfter() async {
    let http = StubHTTP(HTTPResponse(status: 429, headers: ["retry-after": "120"]))

    #expect(await failure(provider(http)) == .rateLimited(retryAfter: 120))
  }

  @Test func reportsAMissingSignIn() async {
    let error = await failure(
      provider(StubHTTP(HTTPResponse(status: 200)), keychain: StubKeychain()))

    guard case .signedOut = error else {
      Issue.record("expected .signedOut, got \(String(describing: error))")
      return
    }
  }
}
