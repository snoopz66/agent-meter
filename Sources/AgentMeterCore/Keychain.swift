import Foundation

public protocol SecretReading: Sendable {
  /// The secret, or nil when the item does not exist or cannot be read.
  func genericPassword(service: String, account: String?) async -> Data?
  func hasGenericPassword(service: String, account: String?) async -> Bool
}

/// Reads Keychain items through `/usr/bin/security`.
///
/// Claude Code, gh and agy write their items with this tool, so it is on each item's access list.
/// A direct Keychain API call from this app makes macOS ask for access.
public struct SecurityKeychain: SecretReading {
  static let tool = URL(filePath: "/usr/bin/security")
  private let runner: any ProcessRunning

  public init(runner: any ProcessRunning = ProcessRunner()) {
    self.runner = runner
  }

  public func genericPassword(service: String, account: String?) async -> Data? {
    let arguments = Self.query(service: service, account: account) + ["-w"]
    guard
      let output = try? await runner.run(Self.tool, arguments: arguments, timeout: .seconds(10)),
      output.status == 0
    else { return nil }
    var secret = output.stdout
    if secret.last == UInt8(ascii: "\n") { secret.removeLast() }
    return secret
  }

  public func hasGenericPassword(service: String, account: String?) async -> Bool {
    let arguments = Self.query(service: service, account: account)
    let output = try? await runner.run(Self.tool, arguments: arguments, timeout: .seconds(10))
    return output?.status == 0
  }

  private static func query(service: String, account: String?) -> [String] {
    var arguments = ["find-generic-password", "-s", service]
    if let account { arguments += ["-a", account] }
    return arguments
  }
}
