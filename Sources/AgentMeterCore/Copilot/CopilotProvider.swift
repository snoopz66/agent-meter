import Foundation

/// GitHub Copilot's monthly quotas, read with the token `gh` keeps.
public struct CopilotProvider: UsageProvider {
  public let id = ProviderID.copilot

  static let endpoint = URL(string: "https://api.github.com/copilot_internal/user")!

  private let locator: ExecutableLocator
  private let runner: any ProcessRunning
  private let http: any HTTPTransport
  private let now: @Sendable () -> Date

  public init(
    locator: ExecutableLocator = ExecutableLocator(),
    runner: any ProcessRunning = ProcessRunner(),
    http: any HTTPTransport = URLSessionTransport(),
    now: @escaping @Sendable () -> Date = { .now }
  ) {
    self.locator = locator
    self.runner = runner
    self.http = http
    self.now = now
  }

  public func isInstalled() async -> Bool {
    locator.find("gh") != nil
  }

  public func fetch() async throws(ProviderError) -> UsageRecord {
    guard let gh = locator.find("gh") else { throw .notInUse }
    let output: ProcessOutput
    do {
      output = try await runner.run(
        gh, arguments: ["auth", "token"], environment: locator.environment(), timeout: .seconds(10))
    } catch {
      throw .failed("`gh auth token` did not answer.")
    }
    let token = String(decoding: output.stdout, as: UTF8.self).trimmingCharacters(
      in: .whitespacesAndNewlines)
    guard output.status == 0, !token.isEmpty else {
      throw .signedOut("Run `gh auth login` to show Copilot's quota.")
    }

    var request = URLRequest(url: Self.endpoint, timeoutInterval: 15)
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("agent-meter", forHTTPHeaderField: "User-Agent")

    let response: HTTPResponse
    do {
      response = try await http.send(request)
    } catch {
      throw .failed("Couldn't reach GitHub.")
    }
    switch response.status {
    case 200: break
    case 401: throw .signedOut("GitHub refused gh's token. Run `gh auth login`.")
    case 403, 404: throw .notInUse
    case 429: throw .rateLimited(retryAfter: response.retryAfter)
    default: throw .failed("GitHub answered with status \(response.status).")
    }

    let usage = try CopilotUsageParser.usage(from: response.body)
    return UsageRecord(
      provider: .copilot, plan: usage.plan, windows: usage.windows, fetchedAt: now())
  }
}

/// Reads the answer of `GET https://api.github.com/copilot_internal/user`.
enum CopilotUsageParser {
  struct Usage {
    let plan: String?
    let windows: [LimitWindow]
  }

  static func usage(from data: Data) throws(ProviderError) -> Usage {
    let payload: Payload
    do {
      let decoder = JSONDecoder()
      decoder.keyDecodingStrategy = .convertFromSnakeCase
      payload = try decoder.decode(Payload.self, from: data)
    } catch {
      throw .failed("GitHub's Copilot answer could not be read.")
    }
    guard let snapshots = payload.quotaSnapshots, !snapshots.isEmpty else { throw .notInUse }

    let resetsAt = ISODate.parse(payload.quotaResetDateUtc)
    let windows = order.compactMap { key, label -> LimitWindow? in
      guard let snapshot = snapshots[key]?.value, snapshot.hasQuota != false,
        snapshot.unlimited != true,
        let used = snapshot.usedFraction
      else { return nil }
      return LimitWindow(id: key, label: label, used: used, resetsAt: resetsAt)
    }
    return Usage(
      plan: plan(sku: payload.accessTypeSku, plan: payload.copilotPlan), windows: windows)
  }

  static let order = [
    ("premium_interactions", "Premium requests"), ("chat", "Chat"), ("completions", "Completions"),
  ]

  static func plan(sku: String?, plan: String?) -> String? {
    if let sku, sku.contains("free") { return "Free" }
    switch plan {
    case "individual": return "Pro"
    case let plan?: return plan.capitalized
    case nil: return nil
    }
  }

  struct Payload: Decodable {
    let accessTypeSku: String?
    let copilotPlan: String?
    let quotaResetDateUtc: String?
    let quotaSnapshots: [String: Lossy<Snapshot>]?
  }

  struct Snapshot: Decodable {
    let entitlement: Double?
    let remaining: Double?
    let percentRemaining: Double?
    let hasQuota: Bool?
    let unlimited: Bool?

    var usedFraction: Double? {
      if let entitlement, entitlement > 0, let remaining {
        return (entitlement - remaining) / entitlement
      }
      return percentRemaining.map { 1 - $0 / 100 }
    }
  }
}
