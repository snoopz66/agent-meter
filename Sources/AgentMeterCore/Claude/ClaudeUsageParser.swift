import Foundation

/// Reads the answer of `GET https://api.anthropic.com/api/oauth/usage`.
///
/// New answers carry a `limits` array, one entry per window, with model-scoped weekly limits.
/// Older answers carry only the `five_hour` and `seven_day*` buckets. Both are read, without duplicates.
enum ClaudeUsageParser {
  static func windows(from data: Data) throws(ProviderError) -> [LimitWindow] {
    let payload: Payload
    do {
      let decoder = JSONDecoder()
      decoder.keyDecodingStrategy = .convertFromSnakeCase
      payload = try decoder.decode(Payload.self, from: data)
    } catch {
      throw .failed("Anthropic's usage answer could not be read.")
    }

    var windows = (payload.limits ?? []).compactMap { $0.value.flatMap(window(from:)) }
    let hasLimits = payload.limits != nil
    let buckets: [(id: String, span: Span, model: String?, bucket: Bucket?, always: Bool)] = [
      ("five_hour", .session, nil, payload.fiveHour?.value, true),
      ("seven_day", .weekly, nil, payload.sevenDay?.value, true),
      ("seven_day_opus", .weekly, "Opus", payload.sevenDayOpus?.value, !hasLimits),
      ("seven_day_sonnet", .weekly, "Sonnet", payload.sevenDaySonnet?.value, !hasLimits),
    ]
    for entry in buckets where entry.always {
      guard let bucket = entry.bucket, let percent = bucket.utilizationPrecise ?? bucket.utilization
      else { continue }
      let label = Span.label(entry.span, model: entry.model)
      guard !windows.contains(where: { $0.label == label }) else { continue }
      windows.append(
        LimitWindow(
          id: entry.id, label: label, used: percent / 100, resetsAt: ISODate.parse(bucket.resetsAt))
      )
    }
    return windows.sorted { rank($0) < rank($1) }
  }

  private static func window(from limit: Limit) -> LimitWindow? {
    guard let percent = limit.percentPrecise ?? limit.percent else { return nil }
    let model = limit.scope?.model?.displayName
    let span = Span(group: limit.group, kind: limit.kind)
    let label =
      span.map { Span.label($0, model: model) } ?? model ?? readable(limit.kind ?? "Limit")
    let id = [limit.kind ?? "limit", model].compactMap(\.self).joined(separator: ":")
    return LimitWindow(
      id: id, label: label, used: percent / 100, resetsAt: ISODate.parse(limit.resetsAt))
  }

  /// Session first, then weekly. General windows before model windows.
  private static func rank(_ window: LimitWindow) -> (Int, Int, String) {
    let text = window.label.lowercased()
    let span = text.hasSuffix("session") ? 0 : text.hasSuffix("weekly") ? 1 : 2
    let general = window.label == "Session" || window.label == "Weekly" ? 0 : 1
    return (span, general, window.label)
  }

  private static func readable(_ kind: String) -> String {
    kind.replacingOccurrences(of: "_", with: " ").capitalized
  }

  enum Span {
    case session, weekly, monthly

    init?(group: String?, kind: String?) {
      let text = "\(group ?? "") \(kind ?? "")".lowercased()
      if text.contains("week") || text.contains("seven_day") {
        self = .weekly
      } else if text.contains("session") || text.contains("hour") {
        self = .session
      } else if text.contains("month") {
        self = .monthly
      } else {
        return nil
      }
    }

    static func label(_ span: Span, model: String?) -> String {
      let name =
        switch span {
        case .session: "Session"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        }
      guard let model else { return name }
      return "\(model) \(name.lowercased())"
    }
  }

  // MARK: - Wire format

  struct Payload: Decodable {
    let limits: [Lossy<Limit>]?
    let fiveHour: Lossy<Bucket>?
    let sevenDay: Lossy<Bucket>?
    let sevenDayOpus: Lossy<Bucket>?
    let sevenDaySonnet: Lossy<Bucket>?
  }

  struct Limit: Decodable {
    let kind: String?
    let group: String?
    let percent: Double?
    let percentPrecise: Double?
    let resetsAt: String?
    let scope: Scope?
  }

  struct Scope: Decodable {
    struct Model: Decodable { let displayName: String? }
    let model: Model?
  }

  struct Bucket: Decodable {
    let utilization: Double?
    let utilizationPrecise: Double?
    let resetsAt: String?
  }
}

/// Decodes a value, or nil when its shape is unexpected. One odd entry does not sink the answer.
struct Lossy<Value: Decodable>: Decodable {
  let value: Value?

  init(from decoder: any Decoder) throws {
    value = try? Value(from: decoder)
  }
}
