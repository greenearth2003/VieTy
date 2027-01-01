import Foundation
import Testing
import VietEngine
@testable import VieTyShared

@Suite struct SettingsCodingTests {
    @Test func defaultsMatchTheDocument() {
        let settings = decode([:])
        #expect(settings == TypingSettings())
        #expect(settings.options == EngineOptions(method: .telex, toneStyle: .traditional, standaloneW: false,
                                                  restore: .full, informalOnsets: false))
        #expect(settings.mode == .vietnamese)
        #expect(!settings.remembersModePerApp)
        #expect(settings.modePerApp.entries.isEmpty)
        #expect(settings.deliveryPerApp.isEmpty)
        #expect(settings.toggleShortcut?.symbols == "⌃⇧Space")
        #expect(settings.flipShortcut?.symbols == "⌃⇧Z")
        #expect(settings.learnedWords.isEmpty)
        #expect(settings.showsStatusItem)
        #expect(settings.detailedLogUntil == nil)
    }

    @Test func keyNamesMatchTheDocument() {
        #expect(Set(SettingsKey.allCases.map(\.rawValue)) == [
            "method", "standaloneW", "informalOnsets", "toneStyle", "restore", "language", "rememberPerApp",
            "perAppLanguage", "appOverrides", "toggleShortcut", "flipShortcut", "learnedWords", "showStatusItem",
            "detailedLogUntil",
        ])
    }

    @Test func everyValueSurvivesARoundTripThroughAPropertyList() throws {
        var settings = TypingSettings()
        settings.options = EngineOptions(method: .vni, toneStyle: .modern, standaloneW: true,
                                         restore: .illegalOnly, informalOnsets: true)
        settings.mode = .english
        settings.remembersModePerApp = true
        settings.modePerApp.remember(.english, for: "com.apple.Terminal")
        settings.modePerApp.remember(.vietnamese, for: "com.apple.Notes")
        settings.deliveryPerApp = ["com.microsoft.Excel": .marked, "a.b": .off, "c.d": .direct, "e.f": .automatic]
        settings.toggleShortcut = Shortcut(keyCode: 9, modifiers: [.control, .option, .command])
        settings.flipShortcut = nil
        settings.learnedWords = ["docs": .english, "theme": .vietnamese]
        settings.showsStatusItem = false
        settings.detailedLogUntil = Date(timeIntervalSinceReferenceDate: 820_000_000)

        var stored: [String: Any] = [:]
        for key in SettingsKey.allCases { stored[key.rawValue] = SettingsCoding.encode(key, of: settings) }
        let decoded = SettingsCoding.decode(try throughPropertyList(stored))
        #expect(decoded.settings == settings)
        #expect(decoded.damaged.isEmpty)
    }

    @Test(arguments: SettingsKey.allCases)
    func aDamagedValueFallsBackAlone(key: SettingsKey) throws {
        // Through a property list, so that numbers have the types real preferences give.
        let garbage = try throughPropertyList(["?", "", 7, -1.5, Data([1, 2]), Date(), [1, 2], ["x": 1], [["app": 3]], ["a b": "off"]])
        for value in garbage where !(key == .detailedLogUntil && value is Date) {
            // A good neighbour must survive.
            let neighbour: SettingsKey = key == .method ? .toneStyle : .method
            let good = key == .method ? "modern" : "vni"
            let (settings, damaged) = SettingsCoding.decode([key.rawValue: value, neighbour.rawValue: good])
            var expected = TypingSettings()
            if key == .method { expected.options.toneStyle = .modern } else { expected.options.method = .vni }
            #expect(settings == expected, "\(key) = \(value)")
            #expect(damaged == [key], "\(key) = \(value)")
        }
    }

    @Test func goodEntriesOfADamagedMapAreKept() {
        let (settings, damaged) = SettingsCoding.decode([
            "learnedWords": ["docs": "english", "as": "vietnamese", "x": "klingon", "UP": "english", "": "english", "n": 1],
            "appOverrides": ["com.a": "off", "com.*": "off", "com.b": "sideways"],
            "perAppLanguage": [["app": "com.a", "language": "en"], "?", ["app": "com.b"], ["language": "vi"]],
        ])
        #expect(settings.learnedWords == ["docs": .english, "as": .vietnamese])
        #expect(settings.deliveryPerApp == ["com.a": .off])
        #expect(settings.modePerApp.entries == [.init(bundleID: "com.a", mode: .english)])
        #expect(damaged == [.learnedWords, .deliveryPerApp, .modePerApp])
    }

    @Test func aStoredShortcutMustBeUsable() {
        func toggle(_ value: Any) -> Shortcut? { decode(["toggleShortcut": value]).toggleShortcut }
        #expect(toggle(["keyCode": 9, "modifiers": ["control", "option"]])?.symbols == "⌃⌥V")
        #expect(toggle("none") == nil)
        for bad: [String: Any] in [
            ["keyCode": 9, "modifiers": ["control"]], ["keyCode": 9, "modifiers": [String]()],
            ["keyCode": 9, "modifiers": ["option", "shift"]], ["keyCode": 9, "modifiers": ["control", "hyper"]],
            ["keyCode": 70_000, "modifiers": ["control", "shift"]], ["keyCode": 53, "modifiers": ["control", "shift"]],
            ["keyCode": 9], ["modifiers": ["control", "shift"]],
        ] {
            #expect(toggle(bad) == .defaultToggle, "\(bad)")
        }
    }

    /// Random property lists under known keys. Decoding must not crash, and what it returns must be storable.
    @Test func randomValuesNeverBreakDecoding() {
        let seed = UInt64.random(in: 0 ... .max)
        var random = SplitMix(state: seed)
        let words = ["telex", "vni", "off", "none", "english", "vi", "app", "language", "keyCode", "modifiers", "control", "", "*"]
        func value(_ depth: Int) -> Any {
            switch Int.random(in: 0..<(depth > 2 ? 5 : 7), using: &random) {
            case 0: return Bool.random(using: &random)
            case 1: return Int.random(in: -3...300, using: &random)
            case 2: return Double.random(in: -1e300...1e300, using: &random)
            case 3, 4: return words.randomElement(using: &random)!
            case 5: return (0..<3).map { _ in value(depth + 1) }
            default:
                return Dictionary((0..<3).map { _ in (words.randomElement(using: &random)!, value(depth + 1)) }) { $1 }
            }
        }
        for _ in 0..<5_000 {
            var stored: [String: Any] = ["schemaVersion": value(0)]
            for key in SettingsKey.allCases { stored[key.rawValue] = value(0) }
            let settings = decode(SettingsSchema.current.migrated(stored))
            var again: [String: Any] = [:]
            for key in SettingsKey.allCases { again[key.rawValue] = SettingsCoding.encode(key, of: settings) }
            let (read, damaged) = SettingsCoding.decode(again)
            #expect(read == settings && damaged.isEmpty, "seed \(seed)")
        }
    }

    @Test func learnedWordsBecomeVerdicts() {
        #expect(decode(["learnedWords": ["docs": "english", "as": "vietnamese"]]).learnedVerdicts
            == ["docs": .english, "as": .vietnamese])
    }
}

private func throughPropertyList<Value>(_ value: Value) throws -> Value {
    let data = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
    return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? Value)
}

private struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
