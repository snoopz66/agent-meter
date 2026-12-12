import Observation
import ServiceManagement

/// Opens Agent Meter at login, through the system's Login Items.
@MainActor
@Observable
final class LoginItem {
  private(set) var status = SMAppService.mainApp.status
  private(set) var error: String?

  var isEnabled: Bool { status == .enabled }
  var needsApproval: Bool { status == .requiresApproval }

  func set(_ enabled: Bool) {
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      error = nil
    } catch {
      self.error = error.localizedDescription
    }
    reload()
  }

  func openSystemSettings() {
    SMAppService.openSystemSettingsLoginItems()
  }

  /// The user can change the item in System Settings at any time.
  func reload() {
    status = SMAppService.mainApp.status
  }
}
