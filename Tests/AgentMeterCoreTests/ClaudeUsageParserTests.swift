import Foundation
import Testing

@testable import AgentMeterCore

@Suite struct ClaudeUsageParserTests {
  @Test func readsLimitsArrayFromRealAnswer() throws {
    let windows = try ClaudeUsageParser.windows(from: fixture("claude"))

    #expect(windows.map(\.label) == ["Weekly", "Fable weekly"])
    #expect(windows.map(\.id) == ["weekly_all", "weekly_scoped:Fable"])
    #expect(approximately(windows[0].used, 0.434))
    #expect(approximately(windows[1].used, 0.821))
    #expect(sameInstant(windows[0].resetsAt, ISODate.parse("2026-12-14T02:00:00.818Z")))
  }

  @Test func readsLegacyBuckets() throws {
    let json = """
      {"five_hour": {"utilization": 12.5, "resets_at": "2026-12-11T15:00:00Z"},
       "seven_day": {"utilization": 40, "resets_at": "2026-12-14T02:00:00Z"},
       "seven_day_opus": {"utilization": 7, "resets_at": null},
       "seven_day_sonnet": null}
      """
    let windows = try ClaudeUsageParser.windows(from: Data(json.utf8))

    #expect(windows.map(\.label) == ["Session", "Weekly", "Opus weekly"])
    #expect(approximately(windows[0].used, 0.125))
    #expect(windows[2].resetsAt == nil)
  }

  @Test func addsSessionBucketMissingFromLimits() throws {
    let json = """
      {"limits": [{"group": "weekly", "kind": "weekly_all", "percent": 50, "resets_at": "2026-12-14T02:00:00Z"}],
       "five_hour": {"utilization": 30, "resets_at": "2026-12-11T15:00:00Z"},
       "seven_day": {"utilization": 50, "resets_at": "2026-12-14T02:00:00Z"},
       "seven_day_opus": {"utilization": 9}}
      """
    let windows = try ClaudeUsageParser.windows(from: Data(json.utf8))

    #expect(windows.map(\.label) == ["Session", "Weekly"])
  }

  @Test func skipsAnEntryWithAnOddShape() throws {
    let json = """
      {"limits": [{"group": "weekly", "kind": "weekly_all", "percent": "lots"},
                  {"group": "session", "kind": "five_hour", "percent": 10}]}
      """
    let windows = try ClaudeUsageParser.windows(from: Data(json.utf8))

    #expect(windows.map(\.label) == ["Session"])
  }

  @Test func rejectsAnswerThatIsNotJSON() {
    #expect(throws: ProviderError.self) { try ClaudeUsageParser.windows(from: Data("<html>".utf8)) }
  }
}
