import Foundation

/// Reads the result of `account/rateLimits/read`.
///
/// New app-servers send `rateLimitsByLimitId`: the general `codex` bucket plus one bucket per model with its own
/// allowance. Old ones send only `rateLimits`. Never count both.
enum CodexUsageParser {
  struct Usage {
    let plan: String?
    let windows: [LimitWindow]
  }

  static func usage(from data: Data) throws(ProviderError) -> Usage {
    let result: Result
    do {
      result = try JSONDecoder().decode(Result.self, from: data)
    } catch {
      throw .failed("Codex's rate limits could not be read.")
    }

    var buckets = (result.rateLimitsByLimitId ?? [:]).compactMap { key, value in
      value.value.map { (key, $0) }
    }
    if buckets.isEmpty, let legacy = result.rateLimits?.value { buckets = [("codex", legacy)] }
    guard !buckets.isEmpty else {
      throw .failed("Codex's app-server answered without rate limits.")
    }
    // The general bucket first, then model buckets by name.
    buckets.sort { ($0.0 == "codex" ? 0 : 1, $0.0) < ($1.0 == "codex" ? 0 : 1, $1.0) }

    var windows: [LimitWindow] = []
    for (key, bucket) in buckets {
      let model =
        key == "codex" || (buckets.count == 1 && bucket.limitName == nil)
        ? nil : (bucket.limitName ?? key)
      for (slot, window) in [("primary", bucket.primary), ("secondary", bucket.secondary)] {
        guard let window, let used = window.usedPercent else { continue }
        let span = span(minutes: window.windowDurationMins)
        let label =
          model.map { name in span.map { "\(name) \($0.lowercased())" } ?? name } ?? span ?? "Limit"
        windows.append(
          LimitWindow(
            id: "\(key).\(slot)", label: label, used: used / 100, resetsAt: date(window.resetsAt)))
      }
    }
    // The spend cap belongs to the account, so it is read once.
    if let cap = buckets.lazy.compactMap({ $0.1.individualLimit }).first
      ?? result.rateLimits?.value?.individualLimit,
      let used = cap.usedFraction
    {
      windows.append(
        LimitWindow(id: "spend", label: "Spend limit", used: used, resetsAt: date(cap.resetsAt)))
    }

    let plan = buckets.lazy.compactMap { $0.1.planType }.first
    return Usage(plan: plan.map(planName), windows: windows)
  }

  static func span(minutes: Double?) -> String? {
    guard let minutes, minutes > 0 else { return nil }
    if minutes >= 28 * 24 * 60 { return "Monthly" }
    if minutes >= 24 * 60 { return minutes == 10080 ? "Weekly" : "\(Int(minutes / 1440))-day" }
    if minutes == 300 { return "Session" }
    return minutes.truncatingRemainder(dividingBy: 60) == 0
      ? "\(Int(minutes / 60))h window" : "\(Int(minutes))m window"
  }

  static func date(_ seconds: Double?) -> Date? {
    guard let seconds, seconds > 0 else { return nil }
    return Date(timeIntervalSince1970: seconds)
  }

  /// Plan names as Codex's own `/status` shows them.
  static func planName(_ wire: String) -> String {
    let names = [
      "free": "Free", "go": "Go", "plus": "Plus", "pro": "Pro", "prolite": "Pro 100",
      "promax": "Pro 500",
      "team": "Business", "business": "Enterprise", "enterprise": "Enterprise", "edu": "Edu",
    ]
    return names[wire] ?? wire.replacingOccurrences(of: "_", with: " ").capitalized
  }

  struct Result: Decodable {
    let rateLimitsByLimitId: [String: Lossy<Bucket>]?
    let rateLimits: Lossy<Bucket>?
  }

  struct Bucket: Decodable {
    let limitName: String?
    let primary: Window?
    let secondary: Window?
    let planType: String?
    let individualLimit: SpendCap?
  }

  struct Window: Decodable {
    let usedPercent: Double?
    let windowDurationMins: Double?
    let resetsAt: Double?
  }

  struct SpendCap: Decodable {
    let limit: Double?
    let used: Double?
    let remainingPercent: Double?
    let resetsAt: Double?

    var usedFraction: Double? {
      if let limit, limit > 0, let used { return used / limit }
      return remainingPercent.map { 1 - $0 / 100 }
    }
  }
}
