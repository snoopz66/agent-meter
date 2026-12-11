import Foundation
import SQLite3

/// Cursor's included usage for the billing period, from the dashboard RPCs the Cursor CLI calls.
/// The token comes from the Cursor CLI, else from the editor's state database.
public struct CursorProvider: UsageProvider {
  public let id = ProviderID.cursor

  static let base = URL(string: "https://api2.cursor.sh/aiserver.v1.DashboardService/")!

  private let locator: ExecutableLocator
  private let http: any HTTPTransport
  private let home: URL
  private let now: @Sendable () -> Date

  public init(
    locator: ExecutableLocator = ExecutableLocator(),
    http: any HTTPTransport = URLSessionTransport(),
    home: URL = .homeDirectory,
    now: @escaping @Sendable () -> Date = { .now }
  ) {
    self.locator = locator
    self.http = http
    self.home = home
    self.now = now
  }

  var cliAuth: URL {
    ProcessInfo.processInfo.environment["CURSOR_AUTH_PATH"].map { URL(filePath: $0) }
      ?? home.appending(path: ".config/cursor/auth.json")
  }

  var stateDatabase: URL {
    home.appending(path: "Library/Application Support/Cursor/User/globalStorage/state.vscdb")
  }

  public func isInstalled() async -> Bool {
    let paths = [
      stateDatabase, cliAuth, home.appending(path: ".cursor"),
      URL(filePath: "/Applications/Cursor.app"),
    ]
    return locator.find("cursor-agent") != nil
      || paths.contains { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
  }

  public func fetch() async throws(ProviderError) -> UsageRecord {
    guard let token = token() else {
      throw .signedOut("Sign in to Cursor, or run `cursor-agent login`.")
    }
    let period = try await call("GetCurrentPeriodUsage", token: token)
    // The plan only names the period and the plan. Without it, the meters still show.
    let plan = try? await call("GetPlanInfo", token: token)
    let usage = try CursorUsageParser.usage(period: period, plan: plan)
    return UsageRecord(
      provider: .cursor, plan: usage.plan, windows: usage.windows, fetchedAt: now())
  }

  private func call(_ method: String, token: String) async throws(ProviderError) -> Data {
    var request = URLRequest(url: Self.base.appending(path: method), timeoutInterval: 15)
    request.httpMethod = "POST"
    request.httpBody = Data("{}".utf8)
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")

    let response: HTTPResponse
    do {
      response = try await http.send(request)
    } catch {
      throw .failed("Couldn't reach Cursor's dashboard.")
    }
    switch response.status {
    case 200: return response.body
    case 401, 403:
      throw .signedOut("Cursor's sign-in has lapsed. Open Cursor, or run `cursor-agent login`.")
    case 429: throw .rateLimited(retryAfter: response.retryAfter)
    default: throw .failed("Cursor's dashboard answered with status \(response.status).")
    }
  }

  /// The CLI's token first, then the editor's.
  private func token() -> String? {
    if let data = try? Data(contentsOf: cliAuth),
      let auth = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let token = auth["accessToken"] as? String, !token.isEmpty
    {
      return token
    }
    let stored = StateDatabase.value(forKey: "cursorAuth/accessToken", in: stateDatabase)
    let token = stored?.trimmingCharacters(in: CharacterSet(charactersIn: "\" \n"))
    return token?.isEmpty == false ? token : nil
  }
}

/// Reads one value from a VS Code style `state.vscdb`. Read-only, but not immutable: the editor may be writing.
enum StateDatabase {
  static func value(forKey key: String, in url: URL) -> String? {
    guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else {
      return nil
    }
    var database: OpaquePointer?
    let uri = "file:\(url.path(percentEncoded: true))?mode=ro"
    guard sqlite3_open_v2(uri, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK
    else {
      sqlite3_close(database)
      return nil
    }
    defer { sqlite3_close(database) }
    sqlite3_busy_timeout(database, 2000)

    var statement: OpaquePointer?
    guard
      sqlite3_prepare_v2(
        database, "SELECT value FROM ItemTable WHERE key = ?1", -1, &statement, nil) == SQLITE_OK
    else { return nil }
    defer { sqlite3_finalize(statement) }
    let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    sqlite3_bind_text(statement, 1, key, -1, transient)

    guard sqlite3_step(statement) == SQLITE_ROW, let bytes = sqlite3_column_blob(statement, 0)
    else { return nil }
    let count = Int(sqlite3_column_bytes(statement, 0))
    return String(decoding: Data(bytes: bytes, count: count), as: UTF8.self)
  }
}

/// Reads `GetCurrentPeriodUsage` and `GetPlanInfo`. Connect sends 64-bit numbers as strings.
enum CursorUsageParser {
  struct Usage {
    let plan: String?
    let windows: [LimitWindow]
  }

  static func usage(period periodData: Data, plan planData: Data?) throws(ProviderError) -> Usage {
    let period: Period
    do {
      period = try JSONDecoder().decode(Period.self, from: periodData)
    } catch {
      throw .failed("Cursor's usage answer could not be read.")
    }
    let plan = planData.flatMap { try? JSONDecoder().decode(PlanAnswer.self, from: $0) }?.planInfo

    let billingEnd = date(millis: period.billingCycleEnd?.value)
    let weekly = plan?.includedUsagePeriod?.isWeekly ?? false
    let includedEnd = weekly ? date(millis: plan?.includedUsageResetsAt?.value) : billingEnd
    let span = weekly ? "Weekly" : "Monthly"

    var windows: [LimitWindow] = []
    let meters = [
      ("included", span, period.planUsage?.totalPercentUsed),
      ("auto", "Auto models", period.planUsage?.autoPercentUsed),
      ("named", "Named models", period.planUsage?.apiPercentUsed),
    ]
    for (id, label, percent) in meters {
      guard let percent = percent?.value else { continue }
      windows.append(LimitWindow(id: id, label: label, used: percent / 100, resetsAt: includedEnd))
    }
    if let limit = period.spendLimitUsage?.individualLimit?.value, limit > 0 {
      let used = period.spendLimitUsage?.individualUsed?.value ?? 0
      windows.append(
        LimitWindow(id: "on-demand", label: "On-demand", used: used / limit, resetsAt: billingEnd))
    }
    return Usage(plan: plan?.planName, windows: windows)
  }

  /// Milliseconds since 1970. A value small enough to be seconds is read as seconds.
  static func date(millis value: Double?) -> Date? {
    guard let value, value > 0 else { return nil }
    return Date(timeIntervalSince1970: value < 100_000_000_000 ? value : value / 1000)
  }

  struct Period: Decodable {
    let billingCycleEnd: Number?
    let planUsage: PlanUsage?
    let spendLimitUsage: SpendLimit?
  }

  struct PlanUsage: Decodable {
    let totalPercentUsed: Number?
    let autoPercentUsed: Number?
    let apiPercentUsed: Number?
  }

  struct SpendLimit: Decodable {
    let individualLimit: Number?
    let individualUsed: Number?
  }

  struct PlanAnswer: Decodable {
    let planInfo: PlanInfo?
  }

  struct PlanInfo: Decodable {
    let planName: String?
    let includedUsagePeriod: Period.Kind?
    let includedUsageResetsAt: Number?
  }

  /// A number sent as a number or as a string.
  struct Number: Decodable {
    let value: Double?

    init(from decoder: any Decoder) throws {
      let container = try decoder.singleValueContainer()
      if let number = try? container.decode(Double.self) {
        value = number
      } else {
        value = (try? container.decode(String.self)).flatMap(Double.init)
      }
    }
  }
}

extension CursorUsageParser.Period {
  /// The included usage period: an enum sent as its number or its name.
  struct Kind: Decodable {
    let isWeekly: Bool

    init(from decoder: any Decoder) throws {
      let container = try decoder.singleValueContainer()
      if let number = try? container.decode(Int.self) {
        isWeekly = number == 2
      } else {
        let name = (try? container.decode(String.self))?.uppercased() ?? ""
        isWeekly = name == "WEEKLY" || name == "INCLUDED_USAGE_PERIOD_WEEKLY"
      }
    }
  }
}
