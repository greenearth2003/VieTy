import AppKit
@testable import VieTySettings
import VieTyShared

final class MemoryStorage: SettingsStorage {
    private var values: [String: Any] = [:]
    func read() -> [String: Any] { values }
    func write(_ new: [String: Any], removing removed: [String]) {
        values.merge(new) { $1 }
        for key in removed { values[key] = nil }
    }
}

final class SilentChannel: SettingsChangeChannel {
    var onChange: (() -> Void)?
    func post() {}
}

func makeModel(status: SystemStatus = SystemStatus(), systemShortcuts: Set<Shortcut> = [],
               _ change: (inout TypingSettings) -> Void = { _ in }) -> SettingsModel {
    let store = SettingsStore(storage: MemoryStorage(), channel: SilentChannel())
    store.update(change)
    return SettingsModel(store: store, system: SystemProbe(status: { status }, systemShortcuts: { systemShortcuts }))
}

func keyEvent(_ characters: String, code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = [], repeated: Bool = false) -> NSEvent {
    NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                     characters: characters, charactersIgnoringModifiers: characters, isARepeat: repeated, keyCode: code)!
}
