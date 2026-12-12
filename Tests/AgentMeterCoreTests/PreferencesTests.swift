import Foundation
import Testing

@testable import AgentMeterCore

@MainActor
@Suite struct PreferencesTests {
  let scratch = ScratchDefaults()

  @Test func keepsSettingsAcrossLaunches() {
    let first = Preferences(defaults: scratch.defaults)
    first.setEnabled(.cursor, false)
    first.refreshMinutes = 15
    first.showsPercent = true
    first.notifiesNearLimit = true

    let second = Preferences(defaults: scratch.defaults)

    #expect(second.disabledProviders == [.cursor])
    #expect(second.refreshMinutes == 15)
    #expect(second.showsPercent)
    #expect(second.notifiesNearLimit)
  }

  @Test func ignoresARefreshIntervalThatIsNotAChoice() {
    scratch.defaults.set(1, forKey: "refreshMinutes")

    let preferences = Preferences(defaults: scratch.defaults)

    #expect(preferences.refreshMinutes == 5)
  }
}
