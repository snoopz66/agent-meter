import Foundation

public enum ProviderID: String, Sendable, Codable, CaseIterable, Identifiable {
  case claude, codex, agy, copilot, cursor

  public var id: String { rawValue }

  public var displayName: String {
    switch self {
    case .claude: "Claude"
    case .codex: "Codex"
    case .agy: "Antigravity"
    case .copilot: "Copilot"
    case .cursor: "Cursor"
    }
  }
}

/// One limit window, such as Claude's 5-hour session.
public struct LimitWindow: Sendable, Codable, Equatable, Identifiable {
  /// Claude's own meter turns to warning at 75 % and to critical at 90 %.
  public static let warningLevel = 0.75
  public static let criticalLevel = 0.9

  public let id: String
  public let label: String
  /// Fraction used. Can pass 1 when a provider allows overage.
  public let used: Double
  public let resetsAt: Date?

  public init(id: String, label: String, used: Double, resetsAt: Date?) {
    self.id = id
    self.label = label
    self.used = max(used, 0)
    self.resetsAt = resetsAt
  }
}

public enum UsageState: Sendable, Codable, Equatable {
  case ok
  /// The windows are the last good ones.
  case stale(reason: String)
  /// The agent is installed but has no usable sign-in.
  case signedOut(help: String)
  /// The provider gives no limits, for example an API-key sign-in.
  case unavailable(reason: String)
}

public struct UsageRecord: Sendable, Codable, Equatable {
  public let provider: ProviderID
  public let plan: String?
  public let account: String?
  public let windows: [LimitWindow]
  public let state: UsageState
  public let fetchedAt: Date

  public init(
    provider: ProviderID,
    plan: String? = nil,
    account: String? = nil,
    windows: [LimitWindow] = [],
    state: UsageState = .ok,
    fetchedAt: Date = .now
  ) {
    self.provider = provider
    self.plan = plan
    self.account = account
    self.windows = windows
    self.state = state
    self.fetchedAt = fetchedAt
  }
}
