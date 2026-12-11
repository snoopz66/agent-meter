import Foundation

enum ISODate {
  /// Parses ISO 8601 with or without fractional seconds. Fractions longer than milliseconds are cut.
  static func parse(_ text: String?) -> Date? {
    guard let text, !text.isEmpty else { return nil }
    let trimmed = text.replacing(#/(\.\d{3})\d+/#) { $0.output.1 }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = formatter.date(from: trimmed) { return date }
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: trimmed)
  }
}

public enum ResetText {
  /// Time left as "now", "45m", "4h 12m" or "2d 12h".
  public static func short(until date: Date, now: Date) -> String {
    let seconds = date.timeIntervalSince(now)
    guard seconds > 0 else { return "now" }
    let minutes = Int((seconds / 60).rounded(.up))
    if minutes < 60 { return "\(minutes)m" }
    let hours = minutes / 60
    if hours < 24 {
      let rest = minutes % 60
      return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m"
    }
    let days = hours / 24
    let rest = hours % 24
    return rest == 0 ? "\(days)d" : "\(days)d \(rest)h"
  }
}
