import Foundation

/// The last good records, so the panel has numbers at start. Keeps no account names.
public struct UsageCache: Sendable {
  public let url: URL

  public init(url: URL) {
    self.url = url
  }

  public static var standard: UsageCache {
    UsageCache(url: .applicationSupportDirectory.appending(path: "AgentMeter/cache.json"))
  }

  public func load() -> [UsageRecord] {
    guard let data = try? Data(contentsOf: url) else { return [] }
    return (try? JSONDecoder().decode([UsageRecord].self, from: data)) ?? []
  }

  public func save(_ records: [UsageRecord]) {
    let anonymous = records.map {
      UsageRecord(
        provider: $0.provider, plan: $0.plan, windows: $0.windows, state: $0.state,
        fetchedAt: $0.fetchedAt)
    }
    guard let data = try? JSONEncoder().encode(anonymous) else { return }
    try? FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: url, options: .atomic)
  }
}
