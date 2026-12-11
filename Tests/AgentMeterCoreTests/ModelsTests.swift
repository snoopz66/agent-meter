import Foundation
import Testing

@testable import AgentMeterCore

@Test func windowKeepsOverageButNotNegative() {
  #expect(LimitWindow(id: "a", label: "A", used: 1.2, resetsAt: nil).used == 1.2)
  #expect(LimitWindow(id: "b", label: "B", used: -0.1, resetsAt: nil).used == 0)
}

@Test func recordRoundTripsThroughJSON() throws {
  let record = UsageRecord(
    provider: .claude,
    plan: "Max 20x",
    windows: [
      LimitWindow(
        id: "five_hour", label: "Session", used: 0.4,
        resetsAt: Date(timeIntervalSince1970: 1_800_000_000))
    ],
    state: .stale(reason: "offline"),
    fetchedAt: Date(timeIntervalSince1970: 1_799_999_000)
  )
  let data = try JSONEncoder().encode(record)
  #expect(try JSONDecoder().decode(UsageRecord.self, from: data) == record)
}
