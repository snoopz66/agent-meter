import AgentMeterCore
import AppKit

/// Stops the refresh loop while the Mac sleeps.
enum SleepWatcher {
  /// The network needs a moment after wake.
  static let wakeDelay: Duration = .seconds(10)

  @MainActor
  static func pauseWhileAsleep(_ store: UsageStore) {
    let center = NSWorkspace.shared.notificationCenter

    _ = center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) {
      _ in
      MainActor.assumeIsolated { store.stop() }
    }

    _ = center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) {
      _ in
      MainActor.assumeIsolated { store.start(after: wakeDelay) }
    }
  }
}
