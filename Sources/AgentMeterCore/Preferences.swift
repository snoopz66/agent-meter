import Foundation
import Observation

/// The user's settings, kept in UserDefaults.
@MainActor
@Observable
public final class Preferences {
  public static let refreshChoices = [5, 10, 15, 30]

  public var disabledProviders: Set<ProviderID> {
    didSet { defaults.set(disabledProviders.map(\.rawValue).sorted(), forKey: Key.disabled) }
  }
  public var refreshMinutes: Int {
    didSet { defaults.set(refreshMinutes, forKey: Key.refreshMinutes) }
  }
  public var showsPercent: Bool {
    didSet { defaults.set(showsPercent, forKey: Key.showsPercent) }
  }
  public var notifiesNearLimit: Bool {
    didSet { defaults.set(notifiesNearLimit, forKey: Key.notifies) }
  }

  @ObservationIgnored private let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults

    let names = defaults.stringArray(forKey: Key.disabled) ?? []
    let minutes = defaults.integer(forKey: Key.refreshMinutes)

    disabledProviders = Set(names.compactMap(ProviderID.init(rawValue:)))
    refreshMinutes = Self.refreshChoices.contains(minutes) ? minutes : Self.refreshChoices[0]
    showsPercent = defaults.bool(forKey: Key.showsPercent)
    notifiesNearLimit = defaults.bool(forKey: Key.notifies)
  }

  public func isEnabled(_ id: ProviderID) -> Bool {
    !disabledProviders.contains(id)
  }

  public func setEnabled(_ id: ProviderID, _ enabled: Bool) {
    if enabled {
      disabledProviders.remove(id)
    } else {
      disabledProviders.insert(id)
    }
  }

  private enum Key {
    static let disabled = "disabledProviders"
    static let refreshMinutes = "refreshMinutes"
    static let showsPercent = "showsPercent"
    static let notifies = "notifiesNearLimit"
  }
}
