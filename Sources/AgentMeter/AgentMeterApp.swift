import AgentMeterCore
import SwiftUI

@main
struct AgentMeterApp: App {
  // A plain `let`: SwiftUI's @State is a macro, and the Command Line Tools lack its plugin.
  // The store is @Observable, so views still update.
  private let store: UsageStore

  init() {
    // Writing to a child that has exited must fail, not kill the app.
    signal(SIGPIPE, SIG_IGN)
    store = UsageStore(providers: [
      ClaudeProvider(), CodexProvider(), AgyProvider(), CopilotProvider(), CursorProvider(),
    ])
    store.start()
  }

  var body: some Scene {
    MenuBarExtra {
      PanelView(store: store)
    } label: {
      Image(systemName: "gauge.with.dots.needle.33percent")
    }
    .menuBarExtraStyle(.window)
  }
}
