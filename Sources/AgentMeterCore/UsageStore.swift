import Foundation
import Observation

/// Holds one record per installed provider and keeps them fresh.
@MainActor
@Observable
public final class UsageStore {
  /// Records in provider order.
  public var records: [UsageRecord] {
    order.compactMap { byProvider[$0] }
  }
  public private(set) var isRefreshing = false
  public private(set) var lastRefresh: Date?

  private var byProvider: [ProviderID: UsageRecord] = [:]

  @ObservationIgnored private let providers: [any UsageProvider]
  @ObservationIgnored private let order: [ProviderID]
  @ObservationIgnored private let cache: UsageCache?
  @ObservationIgnored private let interval: Duration
  @ObservationIgnored private let now: @Sendable () -> Date
  @ObservationIgnored private var lastRun: [ProviderID: Date] = [:]
  @ObservationIgnored private var blockedUntil: [ProviderID: Date] = [:]
  @ObservationIgnored private var strikes: [ProviderID: Int] = [:]
  @ObservationIgnored private var loop: Task<Void, Never>?

  /// A provider never runs twice within this gap, not even on a manual refresh.
  static let minimumGap: TimeInterval = 15
  static let fetchTimeout: Duration = .seconds(20)
  /// Waits after a 429 without `Retry-After`: 5, 10, 20, then 60 minutes.
  static let backoff: [TimeInterval] = [300, 600, 1200, 3600]

  public init(
    providers: [any UsageProvider],
    cache: UsageCache? = .standard,
    interval: Duration = .seconds(300),
    now: @escaping @Sendable () -> Date = { .now }
  ) {
    self.providers = providers
    self.order = providers.map(\.id)
    self.cache = cache
    self.interval = interval
    self.now = now
  }

  /// Shows the cached records, then refreshes now and on every interval.
  public func start() {
    guard loop == nil else { return }
    for record in cache?.load() ?? [] where order.contains(record.provider) {
      byProvider[record.provider] = record
    }
    let interval = interval
    loop = Task { [weak self] in
      while !Task.isCancelled {
        await self?.refresh()
        try? await Task.sleep(for: interval)
      }
    }
  }

  public func stop() {
    loop?.cancel()
    loop = nil
  }

  /// Starts a refresh that belongs to the store, so a view that closes cannot cancel it.
  /// With `maxAge`, refreshes only when the newest data is older than that many seconds.
  public func requestRefresh(ifOlderThan maxAge: TimeInterval? = nil) {
    Task {
      if let maxAge {
        await refreshIfOlder(than: maxAge)
      } else {
        await refresh()
      }
    }
  }

  /// Refreshes when the newest data is older than `maxAge` seconds.
  public func refreshIfOlder(than maxAge: TimeInterval) async {
    guard let lastRefresh, now().timeIntervalSince(lastRefresh) < maxAge else {
      await refresh()
      return
    }
  }

  public func refresh() async {
    guard !isRefreshing else { return }
    isRefreshing = true
    defer { isRefreshing = false }

    let date = now()
    let due = providers.filter { provider in
      if let last = lastRun[provider.id], date.timeIntervalSince(last) < Self.minimumGap {
        return false
      }
      if let until = blockedUntil[provider.id], until > date { return false }
      return true
    }
    for provider in due { lastRun[provider.id] = date }

    let timeout = Self.fetchTimeout
    let outcomes = await withTaskGroup(of: (ProviderID, Outcome).self) { group in
      for provider in due {
        group.addTask { (provider.id, await Self.run(provider, timeout: timeout)) }
      }
      var outcomes: [(ProviderID, Outcome)] = []
      for await outcome in group { outcomes.append(outcome) }
      return outcomes
    }

    for (id, outcome) in outcomes {
      switch outcome {
      case .notInstalled:
        byProvider[id] = nil
      case .record(let record):
        byProvider[id] = record
        strikes[id] = nil
        blockedUntil[id] = nil
      case .failure(.notInUse):
        byProvider[id] = nil
      case .failure(let error):
        byProvider[id] = degraded(byProvider[id], id: id, error: error, at: date)
      case .cancelled:
        // Not the provider's fault: keep its record and let the next refresh run it.
        lastRun[id] = nil
      }
    }
    lastRefresh = date
    cache?.save(records)
  }

  // MARK: - Outcomes

  enum Outcome: Sendable {
    case notInstalled
    case record(UsageRecord)
    case failure(ProviderError)
    /// The refresh itself was cancelled, for example when the app stops.
    case cancelled
  }

  nonisolated static func run(_ provider: any UsageProvider, timeout: Duration) async -> Outcome {
    guard await provider.isInstalled() else { return .notInstalled }
    let outcome = await withTaskGroup(of: Outcome?.self) { group in
      group.addTask {
        do throws(ProviderError) {
          return .record(try await provider.fetch())
        } catch {
          return .failure(error)
        }
      }
      group.addTask {
        try? await Task.sleep(for: timeout)
        return Task.isCancelled ? nil : .failure(.failed("The check took too long."))
      }
      let first = await group.next() ?? nil
      group.cancelAll()
      return first ?? .cancelled
    }
    // A cancelled fetch fails on its way out. That failure says nothing about the provider.
    return Task.isCancelled ? .cancelled : outcome
  }

  /// Keeps the last good windows and says why they are not current.
  private func degraded(_ last: UsageRecord?, id: ProviderID, error: ProviderError, at date: Date)
    -> UsageRecord
  {
    let state: UsageState
    var windows = last?.windows ?? []
    switch error {
    case .signedOut(let help):
      state = .signedOut(help: help)
    case .unavailable(let reason):
      state = .unavailable(reason: reason)
      windows = []
    case .rateLimited(let retryAfter):
      let strike = (strikes[id] ?? 0) + 1
      strikes[id] = strike
      let wait = retryAfter ?? Self.backoff[min(strike, Self.backoff.count) - 1]
      blockedUntil[id] = date.addingTimeInterval(wait)
      let minutes = Int((wait / 60).rounded(.up))
      state = .stale(reason: "The usage endpoint asks to wait. Next check in \(minutes) min.")
    case .failed(let reason):
      state = .stale(reason: reason)
    case .notInUse:
      state = .unavailable(reason: "Not in use.")
    }
    return UsageRecord(
      provider: id,
      plan: last?.plan,
      account: last?.account,
      windows: windows,
      state: state,
      fetchedAt: last?.fetchedAt ?? date
    )
  }
}
