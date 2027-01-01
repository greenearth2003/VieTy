import Foundation

/// Settings in memory, kept equal to the stored ones. Both processes own one. Use it on the main thread only.
public final class SettingsStore {
    public private(set) var settings: TypingSettings
    /// Stored values that could not be read, so a default or only part of a list is in use.
    public private(set) var damagedKeys: Set<SettingsKey>
    /// Called after every change, from this process or the other one.
    public var onChange: ((TypingSettings) -> Void)?

    private let storage: any SettingsStorage
    private let channel: any SettingsChangeChannel
    private let schema: SettingsSchema

    public convenience init(storage: any SettingsStorage = PreferencesStorage(),
                            channel: any SettingsChangeChannel = DistributedChangeChannel()) {
        self.init(storage: storage, channel: channel, schema: .current)
    }

    init(storage: any SettingsStorage, channel: any SettingsChangeChannel, schema: SettingsSchema) {
        self.storage = storage
        self.channel = channel
        self.schema = schema
        (settings, damagedKeys) = SettingsCoding.decode(schema.migrated(storage.read()))
        channel.onChange = { [weak self] in self?.reload() }
    }

    public func reload() {
        adopt(SettingsCoding.decode(schema.migrated(storage.read())))
    }

    /// Applies the change to what is stored now, not to this process's copy, and writes only the keys it touched.
    /// So a word learned by the input method is not lost when the settings window saves something else.
    public func update(_ change: (inout TypingSettings) -> Void) {
        let stored = storage.read()
        var values = schema.migrated(stored)
        let before = SettingsCoding.decode(values).settings
        var after = before
        change(&after)
        guard after != before else { return adopt(SettingsCoding.decode(values)) }

        for key in SettingsKey.allCases {
            let old = SettingsCoding.encode(key, of: before), new = SettingsCoding.encode(key, of: after)
            guard !isSame(old, new) else { continue }
            values[key.rawValue] = merge(from: old, to: new, into: values[key.rawValue])
        }
        if schema.storedVersion(stored) <= schema.version { values[SettingsSchema.versionKey] = schema.version }

        storage.write(values.filter { !isSame(stored[$0.key], $0.value) },
                      removing: stored.keys.filter { values[$0] == nil })
        adopt(SettingsCoding.decode(values))
        channel.post()
    }

    private func adopt(_ decoded: (settings: TypingSettings, damaged: Set<SettingsKey>)) {
        damagedKeys = decoded.damaged
        guard decoded.settings != settings else { return }
        settings = decoded.settings
        onChange?(settings)
    }

    /// Entries this version cannot read may come from a newer one, so they stay unless the user clears the map.
    private func merge(from old: Any, to new: Any, into stored: Any?) -> Any {
        guard let old = old as? [String: String], let new = new as? [String: String], !new.isEmpty,
              var merged = stored as? [String: Any] else { return new }
        for name in old.keys where new[name] == nil { merged[name] = nil }
        for (name, value) in new where old[name] != value { merged[name] = value }
        return merged
    }

    private func isSame(_ left: Any?, _ right: Any) -> Bool {
        guard let left else { return false }
        return (left as AnyObject).isEqual(right)
    }
}
