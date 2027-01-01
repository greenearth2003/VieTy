import SwiftUI
import VietEngine
import VieTyShared

final class SettingsModel: ObservableObject {
    @Published private(set) var settings: TypingSettings
    @Published private(set) var status: SystemStatus
    @Published private(set) var damagedKeys: Set<SettingsKey>
    var showTab: (SettingsTab) -> Void = { _ in }

    private let store: SettingsStore
    private let system: SystemProbe

    init(store: SettingsStore, system: SystemProbe) {
        self.store = store
        self.system = system
        settings = store.settings
        damagedKeys = store.damagedKeys
        status = system.status()
        store.onChange = { [weak self] in
            guard let self else { return }
            settings = $0
            damagedKeys = self.store.damagedKeys
        }
    }

    func refreshStatus() {
        let new = system.status()
        if new != status { status = new }
        if let end = settings.detailedLogUntil, end <= Date() { writesDetailedLog = false }
    }

    var writesDetailedLog: Bool {
        get { settings.detailedLogUntil.map { $0 > Date() } ?? false }
        set {
            store.update {
                $0.detailedLogUntil = newValue ? Date().addingTimeInterval(TypingSettings.detailedLogDuration) : nil
            }
        }
    }

    /// A control that saves at once, as macOS settings do.
    func binding<Value>(_ path: WritableKeyPath<TypingSettings, Value>) -> Binding<Value> {
        Binding(get: { self.settings[keyPath: path] },
                set: { value in self.store.update { $0[keyPath: path] = value } })
    }

    func update(_ change: (inout TypingSettings) -> Void) { store.update(change) }

    var report: String { StatusReport.text(status: status, settings: settings, damagedKeys: damagedKeys) }
}

// MARK: - Shortcuts

extension SettingsModel {
    enum ShortcutProblem: Equatable {
        case notAllowed, sameAsOther, usedBySystem

        var message: String {
            switch self {
            case .notAllowed: "Chưa đổi: tổ hợp cần có Control cùng với Shift, Option hoặc Command."
            case .sameAsOther: "Chưa đổi: tổ hợp này đã dùng cho phím tắt còn lại."
            case .usedBySystem: "macOS đang dùng tổ hợp này nên VieTy có thể không nhận được. Hãy chọn tổ hợp khác."
            }
        }
    }

    /// Saves the shortcut, or returns why it cannot be used.
    func setShortcut(_ shortcut: Shortcut?, at path: WritableKeyPath<TypingSettings, Shortcut?>) -> ShortcutProblem? {
        if let shortcut {
            guard shortcut.isAllowed else { return .notAllowed }
            let other = path == \.toggleShortcut ? settings.flipShortcut : settings.toggleShortcut
            guard shortcut != other else { return .sameAsOther }
        }
        update { $0[keyPath: path] = shortcut }
        return nil
    }

    func systemConflict(_ shortcut: Shortcut?) -> ShortcutProblem? {
        guard let shortcut, system.systemShortcuts().contains(shortcut) else { return nil }
        return .usedBySystem
    }
}
