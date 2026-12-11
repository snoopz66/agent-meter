import Foundation

/// Antigravity's Gemini limits, read with `agy -p /usage`. agy uses its own sign-in, and the call costs no tokens.
public struct AgyProvider: UsageProvider {
  public let id = ProviderID.agy

  /// The Keychain item agy keeps its sign-in in.
  static let keychainService = "gemini"
  static let keychainAccount = "antigravity"

  private let locator: ExecutableLocator
  private let runner: any ProcessRunning
  private let keychain: any SecretReading
  private let now: @Sendable () -> Date

  public init(
    locator: ExecutableLocator = ExecutableLocator(),
    runner: any ProcessRunning = ProcessRunner(),
    keychain: any SecretReading = SecurityKeychain(),
    now: @escaping @Sendable () -> Date = { .now }
  ) {
    self.locator = locator
    self.runner = runner
    self.keychain = keychain
    self.now = now
  }

  public func isInstalled() async -> Bool {
    locator.find("agy") != nil
  }

  public func fetch() async throws(ProviderError) -> UsageRecord {
    guard let agy = locator.find("agy") else { throw .notInUse }
    // Without a sign-in, agy would start one and open a browser. Do not run it then.
    guard
      await keychain.hasGenericPassword(
        service: Self.keychainService, account: Self.keychainAccount)
    else {
      throw .signedOut("Run `agy` to sign in.")
    }

    let output: ProcessOutput
    do {
      output = try await runner.run(
        agy,
        arguments: ["-p", "/usage", "--output-format", "json", "--log-file", "/dev/null"],
        environment: locator.environment(prepending: NoBrowser.directory.map { [$0] } ?? []),
        timeout: .seconds(30)
      )
    } catch .timedOut {
      throw .failed("`agy /usage` took too long.")
    } catch {
      throw .failed("`agy` could not start.")
    }

    return UsageRecord(
      provider: .agy, windows: try AgyUsageParser.windows(from: output.stdout), fetchedAt: now())
  }
}

/// Reads the JSON that `agy -p /usage --output-format json` prints.
enum AgyUsageParser {
  static func windows(from data: Data) throws(ProviderError) -> [LimitWindow] {
    let payload: Payload
    do {
      payload = try JSONDecoder().decode(Payload.self, from: data)
    } catch {
      throw .failed("agy's usage answer could not be read.")
    }

    guard payload.status?.uppercased() == "SUCCESS" else {
      let text = [payload.error, payload.response].compactMap(\.self).joined(separator: " ")
        .lowercased()
      if ["sign in", "sign-in", "login", "log in", "auth"].contains(where: text.contains) {
        throw .signedOut("agy's sign-in has lapsed. Run `agy` to sign in again.")
      }
      throw .failed("agy could not read its usage.")
    }

    let groups = payload.command?.data?.groups ?? []
    return groups.flatMap { group in
      (group.buckets ?? []).compactMap { bucket -> LimitWindow? in
        guard let remaining = bucket.remainingFraction else { return nil }
        let label =
          switch (family(group.name), span(bucket.window ?? bucket.id ?? "")) {
          case (let family?, let span?): "\(family) \(span)"
          case (let family?, nil): family
          case (nil, let span?): span.capitalized
          case (nil, nil): "Limit"
          }
        return LimitWindow(
          id: bucket.id ?? label, label: label, used: 1 - remaining,
          resetsAt: ISODate.parse(bucket.resetTime))
      }
    }
  }

  /// "Gemini Models" is the plan's own limit and gets no prefix. "Claude Models" becomes "Claude".
  static func family(_ name: String?) -> String? {
    guard let name, !name.lowercased().hasPrefix("gemini") else { return nil }
    let trimmed = name.replacingOccurrences(of: " Models", with: "").trimmingCharacters(
      in: .whitespaces)
    return trimmed.isEmpty ? nil : trimmed
  }

  static func span(_ window: String) -> String? {
    let text = window.lowercased()
    if text.contains("week") { return "weekly" }
    if text.contains("5h") || text.contains("hour") || text.contains("session") { return "session" }
    if text.contains("day") { return "daily" }
    return nil
  }

  struct Payload: Decodable {
    let status: String?
    let error: String?
    let response: String?
    let command: Command?
  }

  struct Command: Decodable {
    let data: Body?
  }

  struct Body: Decodable {
    let groups: [Group]?
  }

  struct Group: Decodable {
    let name: String?
    let buckets: [Bucket]?
  }

  struct Bucket: Decodable {
    let id: String?
    let window: String?
    let remainingFraction: Double?
    let resetTime: String?

    enum CodingKeys: String, CodingKey {
      case id, window
      case remainingFraction = "remaining_fraction"
      case resetTime = "reset_time"
    }
  }
}
