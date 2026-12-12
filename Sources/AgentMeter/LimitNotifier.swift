import AgentMeterCore
import Foundation
import UserNotifications

/// Posts a notification when a limit window passes 90 %. Needs the app bundle: `swift run` has none.
@MainActor
final class LimitNotifier: NSObject, UNUserNotificationCenterDelegate {
  private let center = UNUserNotificationCenter.current()

  override init() {
    super.init()
    center.delegate = self
  }

  func requestPermission() async -> Bool {
    (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
  }

  func post(_ provider: ProviderID, _ window: LimitWindow) {
    let percent = window.used.formatted(.percent.precision(.fractionLength(0)))
    let reset =
      window.resetsAt.map { " It resets in \(ResetText.short(until: $0, now: .now))." } ?? ""

    let content = UNMutableNotificationContent()
    content.title = "\(provider.displayName) is near its limit"
    content.body = "\(window.label): \(percent) used.\(reset)"

    // One notification per window: a new one replaces the old one.
    let id = "\(provider.rawValue).\(window.id)"
    center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
  }

  /// Shows the banner also while the panel is open, when the app is active.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner, .sound]
  }
}
