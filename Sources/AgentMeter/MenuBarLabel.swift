import AgentMeterCore
import SwiftUI

/// The menu bar icon. Its needle shows the fullest window. From 90 % it shows a warning.
struct MenuBarLabel: View {
  let store: UsageStore
  let preferences: Preferences

  var body: some View {
    let used = store.highestUse

    HStack(spacing: 4) {
      Image(systemName: Self.symbol(for: used))
      if preferences.showsPercent, let used {
        Text(used, format: .percent.precision(.fractionLength(0)))
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Agent Meter")
    .accessibilityValue(
      used.map { "Fullest limit \($0.formatted(.percent.precision(.fractionLength(0)))) used" }
        ?? ""
    )
  }

  /// Needle positions the symbol has below the warning level. The needle rounds down.
  static let needleSteps = [0, 33, 50, 67]

  static func symbol(for used: Double?) -> String {
    let used = used ?? 0
    if used >= LimitWindow.criticalLevel {
      return "gauge.open.with.lines.needle.84percent.exclamation"
    }

    let step = needleSteps.last { Double($0) / 100 <= used } ?? 0
    return "gauge.with.dots.needle.\(step)percent"
  }
}
