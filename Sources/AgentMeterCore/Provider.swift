import Foundation

public enum ProviderError: Error, Sendable, Equatable {
  /// The agent is installed, but its sign-in is missing or refused. The text says what to do.
  case signedOut(String)
  /// The sign-in has no limits to show, for example an API key.
  case unavailable(String)
  /// The provider asks us to wait. Seconds, when it says how long.
  case rateLimited(retryAfter: TimeInterval?)
  /// Any other failure. The text says why, for a tooltip.
  case failed(String)
  /// The tool is installed, but this account does not use the service, for example `gh` without Copilot.
  /// The provider leaves the panel.
  case notInUse
}

public protocol UsageProvider: Sendable {
  var id: ProviderID { get }
  /// True when the agent is on this Mac. A provider that is not installed stays out of the panel.
  func isInstalled() async -> Bool
  func fetch() async throws(ProviderError) -> UsageRecord
}
