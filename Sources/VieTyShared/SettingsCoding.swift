import Foundation
import VietEngine

/// Keys in the preferences domain.
public enum SettingsKey: String, Sendable, CaseIterable {
    case method, standaloneW, informalOnsets, toneStyle, restore
    case mode = "language"
    case remembersModePerApp = "rememberPerApp"
    case modePerApp = "perAppLanguage"
    case deliveryPerApp = "appOverrides"
    case toggleShortcut, flipShortcut, learnedWords
    case showsStatusItem = "showStatusItem"
    case detailedLogUntil
}

/// Turns stored values into settings and back. Reading never fails: a missing or damaged value becomes its
/// default, and damaged entries of a list are skipped while the good ones stay.
enum SettingsCoding {
    static func decode(_ stored: [String: Any]) -> (settings: TypingSettings, damaged: Set<SettingsKey>) {
        var settings = TypingSettings(), damaged = Set<SettingsKey>()

        func read<Value>(_ key: SettingsKey, into target: inout Value, _ parse: (Any) -> Value?) {
            guard let value = stored[key.rawValue] else { return }
            if let parsed = parse(value) { target = parsed } else { damaged.insert(key) }
        }
        func readMap<Value>(_ key: SettingsKey, into target: inout [String: Value],
                            isValidKey: (String) -> Bool, _ parse: (String) -> Value?) {
            read(key, into: &target) { value in
                guard let map = value as? [String: Any] else { return nil }
                var result: [String: Value] = [:]
                for (name, item) in map {
                    if isValidKey(name), let parsed = (item as? String).flatMap(parse) {
                        result[name] = parsed
                    } else {
                        damaged.insert(key)
                    }
                }
                return result
            }
        }

        read(.method, into: &settings.options.method, rawValue)
        read(.toneStyle, into: &settings.options.toneStyle, rawValue)
        read(.restore, into: &settings.options.restore, rawValue)
        read(.standaloneW, into: &settings.options.standaloneW) { $0 as? Bool }
        read(.informalOnsets, into: &settings.options.informalOnsets) { $0 as? Bool }
        read(.mode, into: &settings.mode, rawValue)
        read(.remembersModePerApp, into: &settings.remembersModePerApp) { $0 as? Bool }
        read(.showsStatusItem, into: &settings.showsStatusItem) { $0 as? Bool }
        read(.detailedLogUntil, into: &settings.detailedLogUntil) { value in
            value as? String == Field.nothing ? .some(nil) : (value as? Date).map { .some($0) }
        }
        read(.toggleShortcut, into: &settings.toggleShortcut, shortcut)
        read(.flipShortcut, into: &settings.flipShortcut, shortcut)
        readMap(.deliveryPerApp, into: &settings.deliveryPerApp, isValidKey: isBundleID) { DeliveryChoice(rawValue: $0) }
        readMap(.learnedWords, into: &settings.learnedWords, isValidKey: isLearnableWord) { Language(rawValue: $0) }
        read(.modePerApp, into: &settings.modePerApp) { value in
            guard let list = value as? [Any] else { return nil }
            let entries = list.compactMap(appMode)
            if entries.count < list.count { damaged.insert(.modePerApp) }
            return AppModeMemory(newestFirst: entries)
        }
        return (settings, damaged)
    }

    static func encode(_ key: SettingsKey, of settings: TypingSettings) -> Any {
        switch key {
        case .method: settings.options.method.rawValue
        case .toneStyle: settings.options.toneStyle.rawValue
        case .restore: settings.options.restore.rawValue
        case .standaloneW: settings.options.standaloneW
        case .informalOnsets: settings.options.informalOnsets
        case .mode: settings.mode.rawValue
        case .remembersModePerApp: settings.remembersModePerApp
        case .showsStatusItem: settings.showsStatusItem
        case .detailedLogUntil: settings.detailedLogUntil ?? Field.nothing
        case .toggleShortcut: encode(settings.toggleShortcut)
        case .flipShortcut: encode(settings.flipShortcut)
        case .deliveryPerApp: settings.deliveryPerApp.mapValues(\.rawValue)
        case .learnedWords: settings.learnedWords.mapValues(\.rawValue)
        case .modePerApp:
            settings.modePerApp.entries.map { [Field.app: $0.bundleID, Field.mode: $0.mode.rawValue] }
        }
    }

    private enum Field {
        static let app = "app", mode = "language"
        static let keyCode = "keyCode", modifiers = "modifiers", nothing = "none"
    }

    private static func rawValue<Value: RawRepresentable>(_ value: Any) -> Value? where Value.RawValue == String {
        (value as? String).flatMap(Value.init(rawValue:))
    }

    /// The outer optional is "could be read", the inner one is "the user has a shortcut".
    private static func shortcut(_ value: Any) -> Shortcut?? {
        if value as? String == Field.nothing { return .some(nil) }
        guard let fields = value as? [String: Any],
              let keyCode = (fields[Field.keyCode] as? Int).flatMap(UInt16.init(exactly:)),
              let names = fields[Field.modifiers] as? [String] else { return nil }
        var modifiers: Shortcut.Modifiers = []
        for name in names {
            guard let known = Shortcut.modifierNames.first(where: { $0.name.lowercased() == name }) else { return nil }
            modifiers.insert(known.flag)
        }
        let shortcut = Shortcut(keyCode: keyCode, modifiers: modifiers)
        return shortcut.isAllowed ? .some(shortcut) : nil
    }

    private static func encode(_ shortcut: Shortcut?) -> Any {
        guard let shortcut else { return Field.nothing }
        let names = Shortcut.modifierNames.filter { shortcut.modifiers.contains($0.flag) }.map { $0.name.lowercased() }
        return [Field.keyCode: Int(shortcut.keyCode), Field.modifiers: names] as [String: Any]
    }

    private static func appMode(_ value: Any) -> AppModeMemory.Entry? {
        guard let fields = value as? [String: Any], let app = fields[Field.app] as? String, isBundleID(app),
              let mode = (fields[Field.mode] as? String).flatMap(InputMode.init(rawValue:)) else { return nil }
        return AppModeMemory.Entry(bundleID: app, mode: mode)
    }

    /// Patterns are not allowed in per-app rules (architecture 6.1).
    private static func isBundleID(_ text: String) -> Bool {
        !text.isEmpty && !text.contains { $0.isWhitespace || $0 == "*" }
    }

    private static func isLearnableWord(_ text: String) -> Bool {
        !text.isEmpty && text == text.lowercased() && !text.contains(where: \.isWhitespace)
    }
}
