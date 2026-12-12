import AgentMeterCore
import SwiftUI

@main
struct AgentMeterApp: App {
  // Plain `let`s: SwiftUI's @State is a macro, and the Command Line Tools lack its plugin.
  // The models are @Observable, so views still update.
  private let preferences: Preferences
  private let store: UsageStore
  private let settings: SettingsWindow

  init() {
    // Writing to a child that has exited must fail, not kill the app.
    signal(SIGPIPE, SIG_IGN)

    let preferences = Preferences()
    let notifier = LimitNotifier()
    let store = UsageStore(
      providers: [
        ClaudeProvider(), CodexProvider(), AgyProvider(), CopilotProvider(), CursorProvider(),
      ],
      preferences: preferences
    )

    store.onNearLimit = { provider, window in
      if preferences.notifiesNearLimit {
        notifier.post(provider, window)
      }
    }
    SleepWatcher.pauseWhileAsleep(store)
    store.start()

    self.preferences = preferences
    self.store = store
    self.settings = SettingsWindow(preferences: preferences, store: store, notifier: notifier)
  }

  var body: some Scene {
    MenuBarExtra {
      PanelView(store: store, openSettings: settings.show)
    } label: {
      MenuBarLabel(store: store, preferences: preferences)
    }
    .menuBarExtraStyle(.window)
  }
}
