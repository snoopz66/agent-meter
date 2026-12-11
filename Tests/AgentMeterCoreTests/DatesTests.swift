import Foundation
import Testing

@testable import AgentMeterCore

@Suite struct DatesTests {
  @Test func parsesMicrosecondsAndOffsets() throws {
    let micro = try #require(ISODate.parse("2026-12-14T02:00:00.797591+00:00"))
    let milli = try #require(ISODate.parse("2026-12-14T02:00:00.797Z"))
    let plain = try #require(ISODate.parse("2026-12-14T02:00:00Z"))

    #expect(sameInstant(micro, milli))
    #expect(sameInstant(micro, plain.addingTimeInterval(0.797)))
    #expect(ISODate.parse("") == nil)
    #expect(ISODate.parse("tomorrow") == nil)
  }

  static let resetCases: [(seconds: Double, expected: String)] = [
    (-5, "now"), (30, "1m"), (2_700, "45m"), (10_800, "3h"),
    (15_120, "4h 12m"), (216_000, "2d 12h"), (604_800, "7d"),
  ]

  @Test(arguments: resetCases)
  func shortResetText(seconds: Double, expected: String) {
    let now = Date(timeIntervalSince1970: 0)
    #expect(ResetText.short(until: now.addingTimeInterval(seconds), now: now) == expected)
  }
}
