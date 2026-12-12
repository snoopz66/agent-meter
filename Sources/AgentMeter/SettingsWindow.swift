import AgentMeterCore
import AppKit
import SwiftUI

/// The settings window. AppKit owns it: a menu bar app's SwiftUI `Settings` scene
/// opens behind other apps' windows.
@MainActor
final class SettingsWindow {
  private let loginItem = LoginItem()
  private let preferences: Preferences
  private let store: UsageStore
  private let notifier: LimitNotifier
  private var window: NSWindow?

  init(preferences: Preferences, store: UsageStore, notifier: LimitNotifier) {
    self.preferences = preferences
    self.store = store
    self.notifier = notifier
  }

  func show() {
    loginItem.reload()

    let window = window ?? makeWindow()
    self.window = window

    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
  }

  private func makeWindow() -> NSWindow {
    let view = SettingsView(
      preferences: preferences, loginItem: loginItem, store: store, notifier: notifier)
    let controller = NSHostingController(rootView: view)
    // The window follows the form's size, also when the Login Items hint appears.
    controller.sizingOptions = .preferredContentSize

    let window = NSWindow(contentViewController: controller)
    window.title = "Agent Meter Settings"
    window.styleMask = [.titled, .closable]
    window.setContentSize(controller.view.fittingSize)
    window.isReleasedWhenClosed = false
    window.center()
    return window
  }
}

struct SettingsView: View {
  @Bindable var preferences: Preferences
  let loginItem: LoginItem
  let store: UsageStore
  let notifier: LimitNotifier

  var body: some View {
    Form {
      Section {
        loginToggle
        Picker("Check every", selection: $preferences.refreshMinutes) {
          ForEach(Preferences.refreshChoices, id: \.self) { minutes in
            Text("\(minutes) minutes").tag(minutes)
          }
        }
        Toggle("Show percent in the menu bar", isOn: $preferences.showsPercent)
        Toggle("Notify when a limit reaches 90 %", isOn: notifyBinding)
      } footer: {
        Text("In Low Power Mode, Agent Meter checks every 15 minutes or less often.")
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      Section("Agents") {
        ForEach(ProviderID.allCases) { provider in
          Toggle(isOn: enabledBinding(provider)) {
            Label {
              Text(provider.displayName)
            } icon: {
              ProviderMark(provider: provider)
            }
          }
        }
      }
    }
    .formStyle(.grouped)
    .frame(width: 420)
    .fixedSize()
  }

  @ViewBuilder
  private var loginToggle: some View {
    Toggle(
      "Open at login",
      isOn: Binding(get: { loginItem.isEnabled || loginItem.needsApproval }, set: loginItem.set))

    if loginItem.needsApproval {
      HStack {
        Text("Allow Agent Meter in Login Items.")
          .foregroundStyle(.secondary)
        Spacer()
        Button("Open Login Items", action: loginItem.openSystemSettings)
      }
    }

    if let error = loginItem.error {
      Text(error)
        .foregroundStyle(.secondary)
    }
  }

  /// Asks for permission when turned on. Turns off again when the user refuses.
  private var notifyBinding: Binding<Bool> {
    Binding(
      get: { preferences.notifiesNearLimit },
      set: { on in
        preferences.notifiesNearLimit = on
        guard on else { return }

        Task {
          if await !notifier.requestPermission() {
            preferences.notifiesNearLimit = false
          }
        }
      }
    )
  }

  /// A provider turned on gets its numbers now, not at the next check.
  private func enabledBinding(_ provider: ProviderID) -> Binding<Bool> {
    Binding(
      get: { preferences.isEnabled(provider) },
      set: { on in
        preferences.setEnabled(provider, on)
        if on {
          store.requestRefresh()
        }
      }
    )
  }
}
