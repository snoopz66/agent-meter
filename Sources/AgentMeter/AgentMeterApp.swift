import AgentMeterCore
import SwiftUI

@main
struct AgentMeterApp: App {
  var body: some Scene {
    MenuBarExtra("Agent Meter", systemImage: "gauge.with.dots.needle.33percent") {
      PanelView()
    }
    .menuBarExtraStyle(.window)
  }
}
