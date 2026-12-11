import Foundation

/// Claude Code's plan limits, read with the sign-in Claude Code keeps in the Keychain.
///
/// Only Claude Code refreshes its token. When the token has expired, the limits pause until Claude Code runs again.
public struct ClaudeProvider: UsageProvider {
  public let id = ProviderID.claude

  static let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!
  static let keychainService = "Claude Code-credentials"

  private let keychain: any SecretReading
  private let http: any HTTPTransport
  private let home: URL
  private let now: @Sendable () -> Date

  public init(
    keychain: any SecretReading = SecurityKeychain(),
    http: any HTTPTransport = URLSessionTransport(),
    home: URL = .homeDirectory,
    now: @escaping @Sendable () -> Date = { .now }
  ) {
    self.keychain = keychain
    self.http = http
    self.home = home
    self.now = now
  }

  public func isInstalled() async -> Bool {
    if FileManager.default.fileExists(
      atPath: home.appending(path: ".claude").path(percentEncoded: false))
    {
      return true
    }
    return await keychain.hasGenericPassword(service: Self.keychainService, account: nil)
  }

  public func fetch() async throws(ProviderError) -> UsageRecord {
    guard let login = await credentials() else {
      throw .signedOut("No Claude Code sign-in found. Run `claude` and sign in.")
    }
    if let expiresAt = login.expiresAt, expiresAt <= now() {
      throw .failed(
        "Limits paused: Claude Code's sign-in token expired. Run Claude Code to renew it.")
    }

    var request = URLRequest(url: Self.endpoint, timeoutInterval: 15)
    request.setValue("Bearer \(login.accessToken)", forHTTPHeaderField: "Authorization")
    request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
    request.setValue("application/json", forHTTPHeaderField: "Accept")

    let response: HTTPResponse
    do {
      response = try await http.send(request)
    } catch {
      throw .failed("Couldn't reach Anthropic's usage endpoint.")
    }
    switch response.status {
    case 200:
      break
    case 401, 403:
      throw .signedOut("Anthropic refused Claude Code's sign-in. Run `claude` to sign in again.")
    case 429:
      throw .rateLimited(retryAfter: response.retryAfter)
    default:
      throw .failed("Anthropic's usage endpoint answered with status \(response.status).")
    }

    let profile = Profile.read(home.appending(path: ".claude.json"))
    return UsageRecord(
      provider: .claude,
      plan: profile.plan ?? login.plan,
      account: profile.email,
      windows: try ClaudeUsageParser.windows(from: response.body),
      fetchedAt: now()
    )
  }

  // MARK: - Sign-in

  struct Login {
    let accessToken: String
    let expiresAt: Date?
    let plan: String?
  }

  /// The Keychain item first, then the file that Claude Code uses where there is no Keychain.
  private func credentials() async -> Login? {
    if let data = await keychain.genericPassword(service: Self.keychainService, account: nil),
      let login = Self.login(from: data)
    {
      return login
    }
    let file = home.appending(path: ".claude/.credentials.json")
    return (try? Data(contentsOf: file)).flatMap(Self.login(from:))
  }

  static func login(from data: Data) -> Login? {
    struct Stored: Decodable {
      struct OAuth: Decodable {
        let accessToken: String
        let expiresAt: Double?
        let subscriptionType: String?
        let rateLimitTier: String?
      }
      let claudeAiOauth: OAuth?
    }
    guard let oauth = (try? JSONDecoder().decode(Stored.self, from: data))?.claudeAiOauth,
      !oauth.accessToken.isEmpty
    else { return nil }
    return Login(
      accessToken: oauth.accessToken,
      expiresAt: oauth.expiresAt.map { Date(timeIntervalSince1970: $0 / 1000) },
      plan: planLabel(tier: oauth.rateLimitTier, subscription: oauth.subscriptionType)
    )
  }

  static func planLabel(tier: String?, subscription: String?) -> String? {
    if let tier {
      if tier.contains("max_20x") { return "Max 20x" }
      if tier.contains("max_5x") { return "Max 5x" }
    }
    guard let subscription, !subscription.isEmpty else { return nil }
    return subscription.capitalized
  }

  /// The account as Claude Code's profile names it.
  struct Profile {
    let plan: String?
    let email: String?

    static func read(_ url: URL) -> Profile {
      struct Stored: Decodable {
        struct Account: Decodable {
          let planDisplayName: String?
          let emailAddress: String?
        }
        let oauthAccount: Account?
      }
      let account = (try? Data(contentsOf: url))
        .flatMap { try? JSONDecoder().decode(Stored.self, from: $0) }?.oauthAccount
      return Profile(plan: account?.planDisplayName, email: account?.emailAddress)
    }
  }
}
