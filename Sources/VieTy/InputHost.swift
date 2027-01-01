import Foundation
import TypingCore
import VietEngine
import VieTyShared

/// What all controllers of the process share: settings, the typing hub and the field in use. Main thread only.
final class InputHost {
    /// Set before the IMK server starts, because IMK creates the controllers itself.
    static var current: InputHost!

    let store: SettingsStore
    let hub: TypingHub
    weak var activeController: VieTyInputController?
    /// Set while a background app seems to keep Secure Input on.
    var secureInputWarning: String?
    /// The mode or another setting changed.
    var onChange: (() -> Void)?
    /// The mode changed because the user came back to an app, so nobody pressed anything.
    var onRememberedMode: ((InputMode, _ bundleID: String) -> Void)?

    /// Changes made while a key was handled. They are saved right afterwards, so that no key waits for the disk.
    private var unsaved: [(inout TypingSettings) -> Void] = []
    private var detailsUntil: Date?
    let detailedLog: DetailedLog

    init(store: SettingsStore, environment: any TypingEnvironment,
         writeLog: @escaping (DiagnosticLog.Entry, BundleID?) -> Void = DiagnosticLog.write) {
        self.store = store
        detailedLog = DetailedLog(write: writeLog)
        hub = TypingHub(environment: environment)
        store.onChange = { [weak self] _ in self?.useSettings() }
        hub.onLanguageChange = { [weak self] in self?.languageChanged($0, bundleID: $1, reason: $2) }
        hub.onLearn = { [weak self] keys, verdict in
            self?.save { $0.learnedWords[keys] = verdict == .english ? .english : .vietnamese }
        }
        useSettings()
    }

    /// Includes what is not saved yet.
    var settings: TypingSettings {
        var settings = store.settings
        for change in unsaved { change(&settings) }
        return settings
    }

    // MARK: - Commands

    func setMode(_ mode: InputMode, from controller: VieTyInputController?) {
        controller?.closeWord()
        hub.setLanguage(mode.language, bundleID: controller?.bundleID)
    }

    func toggleMode() {
        setMode(settings.mode == .vietnamese ? .english : .vietnamese, from: activeController)
    }

    func setDelivery(_ choice: DeliveryChoice, for bundleID: String?) {
        guard let bundleID else { return }
        store.update { $0.deliveryPerApp[bundleID] = choice == .automatic ? nil : choice }
    }

    func menuState(for bundleID: String?) -> InputMenu.State {
        let settings = settings
        return InputMenu.State(mode: settings.mode, method: settings.options.method,
                               appName: bundleID.map(AppName.of), delivery: bundleID.map(settings.delivery) ?? .automatic,
                               secureInputWarning: secureInputWarning)
    }

    /// Before sleep and when another user takes over.
    func forgetTypedText() { activeController?.forgetEverything() }

    // MARK: - Settings

    private func languageChanged(_ language: Language, bundleID: String?, reason: LanguageChangeReason) {
        let mode = InputMode(language)
        save {
            $0.mode = mode
            if $0.remembersModePerApp, reason != .rememberedApp, let bundleID { $0.modePerApp.remember(mode, for: bundleID) }
        }
        onChange?()
        if reason == .rememberedApp, let bundleID { onRememberedMode?(mode, bundleID) }
    }

    private func save(_ change: @escaping (inout TypingSettings) -> Void) {
        unsaved.append(change)
        guard unsaved.count == 1 else { return }
        DispatchQueue.main.async { [self] in
            store.update { settings in
                for change in unsaved { change(&settings) }
                unsaved = []
            }
        }
    }

    private func useSettings() {
        let settings = settings
        hub.settings = SessionSettings(settings)
        if settings.detailedLogUntil != detailsUntil { useDetailedLog(until: settings.detailedLogUntil) }
        onChange?()
    }

    private func useDetailedLog(until end: Date?) {
        detailsUntil = end
        guard let end, end.timeIntervalSinceNow > 0 else {
            hub.diagnostics.stopDetails()
            detailedLog.stop()
            return
        }
        detailedLog.start(totals: hub.diagnostics.counters, until: end)
        hub.diagnostics.startDetails(now: hub.environment.now, lasting: end.timeIntervalSinceNow) { [detailedLog] in
            detailedLog.add($1, app: $0)
        }
    }
}

// MARK: - Settings in the words of TypingCore

extension InputMode {
    init(_ language: Language) { self = language == .vietnamese ? .vietnamese : .english }
    var language: Language { self == .vietnamese ? .vietnamese : .english }
}

extension SessionSettings {
    init(_ settings: TypingSettings) {
        self.init()
        engineOptions = settings.options
        learned = settings.learnedVerdicts
        language = settings.mode.language
        remembersLanguagePerApp = settings.remembersModePerApp
        languagePerApp = Dictionary(settings.modePerApp.entries.map { ($0.bundleID, $0.mode.language) }) { first, _ in first }
        overrides = settings.deliveryPerApp.compactMapValues(DeliveryOverride.init)
        toggleShortcut = settings.toggleShortcut.map(KeyCombination.init)
        flipShortcut = settings.flipShortcut.map(KeyCombination.init)
    }
}

private extension DeliveryOverride {
    init?(_ choice: DeliveryChoice) {
        switch choice {
        case .automatic: return nil
        case .direct: self = .withoutUnderline
        case .marked: self = .withUnderline
        case .off: self = .off
        }
    }
}

private extension KeyCombination {
    init(_ shortcut: Shortcut) {
        self.init(keyCode: shortcut.keyCode, modifiers: KeyModifiers(rawValue: shortcut.modifiers.rawValue))
    }
}
