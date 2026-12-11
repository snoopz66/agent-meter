import AppKit
import SwiftUI

struct PanelView: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Agent Meter")
        .font(.headline)
      Text("No usage data yet.")
        .foregroundStyle(.secondary)
      Divider()
      Button("Quit Agent Meter") {
        NSApplication.shared.terminate(nil)
      }
      .keyboardShortcut("q")
    }
    .padding()
    .frame(width: 340, alignment: .leading)
  }
}
