import Foundation

public protocol SettingsStorage: AnyObject {
    /// Every value of the domain, including keys this version does not know.
    func read() -> [String: Any]
    /// Keys in neither argument keep their value.
    func write(_ values: [String: Any], removing removed: [String])
}

/// The same preferences that `UserDefaults(suiteName:)` and the `defaults` tool see. CFPreferences is used because
/// it reads this domain alone, without falling back to global values or launch arguments, and writes in one step.
public final class PreferencesStorage: SettingsStorage {
    private let domain: CFString

    public init(domain: String = VieTyIdentifiers.settingsDomain) { self.domain = domain as CFString }

    public func read() -> [String: Any] {
        synchronize()
        let values = CFPreferencesCopyMultiple(nil, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return values as? [String: Any] ?? [:]
    }

    public func write(_ values: [String: Any], removing removed: [String]) {
        CFPreferencesSetMultiple(values as CFDictionary, removed as CFArray, domain,
                                 kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        synchronize()
    }

    /// The other process reads as soon as it gets the notification, so a write must have arrived before that,
    /// and a read must not use this process's old copy.
    private func synchronize() {
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
}
