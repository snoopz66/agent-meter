import Foundation
import Testing

@testable import AgentMeterCore

@MainActor
@Suite struct UsageStoreTests {
  let clock = TestClock()
  let scratch = ScratchDefaults()
  let preferences: Preferences

  init() {
    preferences = Preferences(defaults: scratch.defaults)
  }

  func store(_ providers: [any UsageProvider]) -> UsageStore {
    let clock = clock
    return UsageStore(
      providers: providers, preferences: preferences, cache: nil, now: { clock.now })
  }

  func record(used: Double) -> UsageRecord {
    UsageRecord(
      provider: .claude,
      plan: "Max",
      windows: [LimitWindow(id: "weekly", label: "Weekly", used: used, resetsAt: nil)],
      fetchedAt: clock.now
    )
  }

  @Test func failureKeepsTheLastWindowsAndMarksThemStale() async {
    let good = record(used: 0.4)
    let provider = ScriptedProvider(
      .claude, outcomes: [.success(good), .failure(.failed("Offline."))])
    let store = store([provider])

    await store.refresh()
    clock.advance(60)
    await store.refresh()

    let current = store.records.first
    #expect(current?.windows == good.windows)
    #expect(current?.plan == "Max")
    #expect(current?.state == .stale(reason: "Offline."))
    #expect(current?.fetchedAt == good.fetchedAt)
  }

  @Test func waitsAsLongAsRetryAfterSays() async {
    let provider = ScriptedProvider(
      .claude, outcomes: [.failure(.rateLimited(retryAfter: 600)), .success(record(used: 0.1))])
    let store = store([provider])

    await store.refresh()
    clock.advance(60)
    await store.refresh()
    #expect(await provider.calls == 1)

    clock.advance(600)
    await store.refresh()
    #expect(await provider.calls == 2)
    #expect(store.records.first?.state == .ok)
  }

  @Test func neverRunsAProviderTwiceWithinTheGap() async {
    let provider = ScriptedProvider(
      .claude, outcomes: [.success(record(used: 0.1)), .success(record(used: 0.2))])
    let store = store([provider])

    await store.refresh()
    clock.advance(5)
    await store.refresh()

    #expect(await provider.calls == 1)
  }

  @Test func aCancelledRefreshKeepsTheRecordAndRetriesNextTime() async {
    let good = record(used: 0.4)
    let provider = ScriptedProvider(
      .claude, outcomes: [.success(good), .success(record(used: 0.5))])
    let store = store([provider])
    await store.refresh()

    await provider.setDelay(.seconds(10))
    clock.advance(60)
    let refresh = Task { await store.refresh() }
    try? await Task.sleep(for: .milliseconds(100))
    refresh.cancel()
    await refresh.value

    #expect(store.records.first == good)

    await provider.setDelay(nil)
    clock.advance(1)
    await store.refresh()

    #expect(await provider.calls == 3)
    #expect(store.records.first?.windows.first?.used == 0.5)
  }

  @Test func skipsAndHidesADisabledProvider() async {
    let provider = ScriptedProvider(.claude, outcomes: [.success(record(used: 0.1))])
    let store = store([provider])
    await store.refresh()
    preferences.setEnabled(.claude, false)
    clock.advance(60)

    await store.refresh()

    #expect(store.records.isEmpty)
    #expect(await provider.calls == 1)
  }

  @Test func lowPowerModeStretchesTheRefreshIntervalTo15Minutes() {
    #expect(UsageStore.refreshInterval(minutes: 5, lowPower: false) == 300)
    #expect(UsageStore.refreshInterval(minutes: 5, lowPower: true) == 900)
    #expect(UsageStore.refreshInterval(minutes: 30, lowPower: true) == 1800)
  }

  @Test func reportsAWindowThatCrossesTheCriticalLevel() async {
    let provider = ScriptedProvider(
      .claude, outcomes: [.success(record(used: 0.8)), .success(record(used: 0.92))])
    let store = store([provider])
    var reported: [(ProviderID, String)] = []
    store.onNearLimit = { reported.append(($0, $1.label)) }

    await store.refresh()
    clock.advance(60)
    await store.refresh()

    #expect(reported.map(\.0) == [.claude])
    #expect(reported.map(\.1) == ["Weekly"])
  }

  @Test func staysQuietWhileAWindowStaysAboveTheCriticalLevel() async {
    let provider = ScriptedProvider(
      .claude, outcomes: [.success(record(used: 0.92)), .success(record(used: 0.95))])
    let store = store([provider])
    var reports = 0
    store.onNearLimit = { _, _ in reports += 1 }

    await store.refresh()
    clock.advance(60)
    await store.refresh()

    #expect(reports == 0)
  }

  @Test func leavesOutAProviderThatIsNotInstalled() async {
    let provider = ScriptedProvider(.codex, installed: false)
    let store = store([provider])

    await store.refresh()

    #expect(store.records.isEmpty)
    #expect(await provider.calls == 0)
  }

  @Test func keepsProviderOrder() async {
    let codex = ScriptedProvider(
      .codex, outcomes: [.success(UsageRecord(provider: .codex, fetchedAt: clock.now))])
    let claude = ScriptedProvider(.claude, outcomes: [.success(record(used: 0.1))])
    let store = store([claude, codex])

    await store.refresh()

    #expect(store.records.map(\.provider) == [.claude, .codex])
  }
}
