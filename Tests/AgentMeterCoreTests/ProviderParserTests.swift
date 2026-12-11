import Foundation
import Testing

@testable import AgentMeterCore

@Suite struct CopilotParserTests {
  @Test func readsTheFreePlanAndSkipsAQuotaItDoesNotHave() throws {
    let usage = try CopilotUsageParser.usage(from: fixture("copilot"))

    #expect(usage.plan == "Free")
    #expect(usage.windows.map(\.label) == ["Chat", "Completions"])
    #expect(usage.windows.allSatisfy { $0.used == 0 })
    #expect(sameInstant(usage.windows.first?.resetsAt, ISODate.parse("2027-01-01T00:00:00Z")))
  }

  @Test func countsUsedPremiumRequests() throws {
    let json = """
      {"copilot_plan": "individual", "quota_reset_date_utc": "2027-01-01T00:00:00.000Z",
       "quota_snapshots": {"premium_interactions": {"entitlement": 300, "remaining": 120, "has_quota": true},
                           "chat": {"unlimited": true, "has_quota": true}}}
      """
    let usage = try CopilotUsageParser.usage(from: Data(json.utf8))

    #expect(usage.plan == "Pro")
    #expect(usage.windows.map(\.label) == ["Premium requests"])
    #expect(approximately(usage.windows[0].used, 0.6))
  }

  @Test func leavesThePanelWithoutSnapshots() {
    #expect(throws: ProviderError.notInUse) {
      try CopilotUsageParser.usage(from: Data(#"{"copilot_plan": "individual"}"#.utf8))
    }
  }
}

@Suite struct AgyParserTests {
  @Test func readsTheRealAnswer() throws {
    let windows = try AgyUsageParser.windows(from: fixture("agy"))

    #expect(windows.map(\.label) == ["Weekly"])
    #expect(windows[0].id == "gemini-weekly")
    #expect(windows[0].used == 0)
    #expect(sameInstant(windows[0].resetsAt, ISODate.parse("2026-12-18T13:17:01Z")))
  }

  @Test func namesModelGroupsAndSessionWindows() throws {
    let json = """
      {"status": "SUCCESS", "command": {"data": {"groups": [
        {"name": "Gemini Models", "buckets": [{"id": "gemini-5h", "window": "5h", "remaining_fraction": 0.75}]},
        {"name": "Claude Models", "buckets": [{"id": "claude-weekly", "window": "weekly", "remaining_fraction": 0.1}]}
      ]}}}
      """
    let windows = try AgyUsageParser.windows(from: Data(json.utf8))

    #expect(windows.map(\.label) == ["Session", "Claude weekly"])
    #expect(approximately(windows[0].used, 0.25))
    #expect(approximately(windows[1].used, 0.9))
  }

  @Test func reportsALapsedSignIn() {
    let json = #"{"status": "ERROR", "error": "Please sign in to continue"}"#
    #expect(
      throws: ProviderError.signedOut("agy's sign-in has lapsed. Run `agy` to sign in again.")
    ) {
      try AgyUsageParser.windows(from: Data(json.utf8))
    }
  }
}

@Suite struct CodexParserTests {
  @Test func readsGeneralAndModelBucketsOnce() throws {
    let usage = try CodexUsageParser.usage(from: fixture("codex"))

    #expect(usage.plan == "Plus")
    #expect(usage.windows.map(\.label) == ["Session", "Weekly", "GPT-5.1-Codex-Max weekly"])
    #expect(approximately(usage.windows[1].used, 0.4))
    #expect(usage.windows[0].resetsAt == Date(timeIntervalSince1970: 1_797_000_000))
  }

  @Test func readsTheLegacyViewAndASpendCap() throws {
    let json = """
      {"rateLimits": {"primary": {"usedPercent": 80, "windowDurationMins": 300, "resetsAt": 1797000000},
                      "planType": "team",
                      "individualLimit": {"limit": 50, "used": 10, "resetsAt": 1797900000}}}
      """
    let usage = try CodexUsageParser.usage(from: Data(json.utf8))

    #expect(usage.plan == "Business")
    #expect(usage.windows.map(\.label) == ["Session", "Spend limit"])
    #expect(approximately(usage.windows[1].used, 0.2))
  }

  @Test func rejectsAnAnswerWithoutLimits() {
    #expect(throws: ProviderError.self) { try CodexUsageParser.usage(from: Data("{}".utf8)) }
  }
}

@Suite struct CodexRPCTests {
  /// A fake app-server: answers each request by id, with a notification in between.
  final class FakeServer: @unchecked Sendable {
    let lines: AsyncStream<Data>
    private let continuation: AsyncStream<Data>.Continuation
    private let rateLimits: String
    private(set) var methods: [String] = []

    init(rateLimits: String) {
      (lines, continuation) = AsyncStream.makeStream(of: Data.self)
      self.rateLimits = rateLimits
    }

    func receive(_ data: Data) throws {
      let message = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
      let method = try #require(message["method"] as? String)
      methods.append(method)
      guard let id = message["id"] as? Int else { return }
      continuation.yield(Data(#"{"jsonrpc":"2.0","method":"account/updated","params":{}}"#.utf8))
      let result = method == "account/rateLimits/read" ? rateLimits : "{}"
      continuation.yield(Data(#"{"jsonrpc":"2.0","id":\#(id),"result":\#(result)}"#.utf8))
    }
  }

  @Test func initializesThenAsksForRateLimits() async throws {
    let server = FakeServer(rateLimits: #"{"rateLimits": {"planType": "pro"}}"#)

    let result = try await CodexRPC.rateLimits(send: server.receive, lines: server.lines)

    #expect(server.methods == ["initialize", "initialized", "account/rateLimits/read"])
    let object = try JSONSerialization.jsonObject(with: result) as? [String: Any]
    #expect((object?["rateLimits"] as? [String: Any])?["planType"] as? String == "pro")
  }

  @Test func splitsLinesAcrossChunks() {
    let splitter = LineSplitter()
    #expect(splitter.append(Data("{\"a\":".utf8)).isEmpty)
    #expect(
      splitter.append(Data("1}\n{\"b\":2}\n{".utf8)).map { String(decoding: $0, as: UTF8.self) }
        == [
          "{\"a\":1}", "{\"b\":2}",
        ])
  }
}

@Suite struct CursorParserTests {
  @Test func readsMetersAndOnDemandSpend() throws {
    let usage = try CursorUsageParser.usage(
      period: fixture("cursor-period"), plan: fixture("cursor-plan"))

    #expect(usage.plan == "Pro")
    #expect(usage.windows.map(\.label) == ["Monthly", "Auto models", "Named models", "On-demand"])
    #expect(approximately(usage.windows[0].used, 0.617))
    #expect(approximately(usage.windows[3].used, 0.25))
    #expect(usage.windows[0].resetsAt == Date(timeIntervalSince1970: 1_767_225_600))
  }

  @Test func usesTheWeeklyResetWhenThePlanSaysSo() throws {
    let plan =
      #"{"planInfo": {"planName": "Pro+", "includedUsagePeriod": 2, "includedUsageResetsAt": "1797000000"}}"#
    let usage = try CursorUsageParser.usage(period: fixture("cursor-period"), plan: Data(plan.utf8))

    #expect(usage.windows[0].label == "Weekly")
    #expect(usage.windows[0].resetsAt == Date(timeIntervalSince1970: 1_797_000_000))
  }

  @Test func readsAValueFromAStateDatabase() throws {
    let url = try temporaryHome().appending(path: "state vscdb")
    let sqlite = URL(filePath: "/usr/bin/sqlite3")
    let process = try Process.run(
      sqlite,
      arguments: [
        url.path(percentEncoded: false),
        "CREATE TABLE ItemTable (key TEXT UNIQUE, value BLOB); INSERT INTO ItemTable VALUES ('cursorAuth/accessToken', 'abc');",
      ])
    process.waitUntilExit()

    #expect(StateDatabase.value(forKey: "cursorAuth/accessToken", in: url) == "abc")
    #expect(StateDatabase.value(forKey: "missing", in: url) == nil)
  }
}
