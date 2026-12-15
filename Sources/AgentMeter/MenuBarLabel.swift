import AgentMeterCore
import SwiftUI

/// The menu bar icon. Its ring of dots shows the fullest window.
struct MenuBarLabel: View {
  let store: UsageStore
  let preferences: Preferences

  var body: some View {
    let used = store.highestUse

    HStack(spacing: 4) {
      Image(nsImage: MenuBarIcon.images[MenuBarIcon.litDots(for: used ?? 0)])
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
}
