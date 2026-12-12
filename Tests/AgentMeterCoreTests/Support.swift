import Foundation
import Testing

@testable import AgentMeterCore

func fixture(_ name: String) throws -> Data {
  let url = try #require(
    Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
  return try Data(contentsOf: url)
}

func temporaryHome() throws -> URL {
  let url = FileManager.default.temporaryDirectory.appending(
    path: "agent-meter-tests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}

func approximately(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

/// Equal to the millisecond. Dates parsed from different spellings differ in the last bits.
func sameInstant(_ a: Date?, _ b: Date?) -> Bool {
  guard let a, let b else { return a == nil && b == nil }
  return abs(a.timeIntervalSince(b)) < 0.001
}

struct StubKeychain: SecretReading {
  var items: [String: Data] = [:]

  func genericPassword(service: String, account: String?) async -> Data? { items[service] }
  func hasGenericPassword(service: String, account: String?) async -> Bool { items[service] != nil }
}

actor StubHTTP: HTTPTransport {
  private(set) var requests: [URLRequest] = []
  private let response: HTTPResponse

  init(_ response: HTTPResponse) { self.response = response }

  func send(_ request: URLRequest) async throws -> HTTPResponse {
    requests.append(request)
    return response
  }
}

/// A UserDefaults suite in the temporary folder. An absolute suite name is a file path,
/// so the test leaves nothing in ~/Library/Preferences.
final class ScratchDefaults {
  let defaults = UserDefaults(
    suiteName: FileManager.default.temporaryDirectory
      .appending(path: "agent-meter-tests-\(UUID().uuidString)").path)!
}

final class TestClock: @unchecked Sendable {
  private let lock = NSLock()
  private var date = Date(timeIntervalSince1970: 1_800_000_000)

  var now: Date { lock.withLock { date } }
  func advance(_ seconds: TimeInterval) { lock.withLock { date += seconds } }
}

actor ScriptedProvider: UsageProvider {
  nonisolated let id: ProviderID
  private var outcomes: [Result<UsageRecord, ProviderError>]
  private(set) var installed: Bool
  private(set) var calls = 0
  /// Makes each fetch this slow, like agy. A cancelled wait fails, like a killed process.
  private var delay: Duration?

  func setDelay(_ delay: Duration?) { self.delay = delay }

  init(
    _ id: ProviderID, installed: Bool = true, outcomes: [Result<UsageRecord, ProviderError>] = []
  ) {
    self.id = id
    self.installed = installed
    self.outcomes = outcomes
  }

  func isInstalled() -> Bool { installed }

  func fetch() async throws(ProviderError) -> UsageRecord {
    calls += 1
    if let delay {
      do {
        try await Task.sleep(for: delay)
      } catch {
        throw .failed("Stopped.")
      }
    }
    guard !outcomes.isEmpty else { throw .failed("No scripted outcome.") }
    return try outcomes.removeFirst().get()
  }
}
