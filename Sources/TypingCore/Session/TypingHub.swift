import Foundation
import VietEngine

/// The parts of the system a session looks at. Everything here is read while a key is handled, so it must be fast.
public protocol TypingEnvironment: AnyObject {
    /// Seconds on a clock that never goes back.
    var now: TimeInterval { get }
    /// How often a mouse button was pressed. Only changes matter.
    var mouseDownCount: UInt64 { get }
    var isSecureInputOn: Bool { get }
    /// Asked only while Secure Input is on, at the start of a word.
    func secureInputHolder(forClient bundleID: String?) -> SecureInputHolder
}

public struct SessionSettings: Sendable {
    public var engineOptions = EngineOptions()
    /// For `Engine.learned`.
    public var learned: [String: Verdict] = [:]
    /// What the keys produce now. `.english` leaves every key to the app.
    public var language = Language.vietnamese
    public var remembersLanguagePerApp = false
    public var languagePerApp: [String: Language] = [:]
    public var overrides: [String: DeliveryOverride] = [:]
    public var toggleShortcut: KeyCombination? = .controlShiftSpace
    public var flipShortcut: KeyCombination? = .controlShiftZ

    public init() {}
}

/// What all sessions of the process share. Use it, and the sessions, on the main thread only.
public final class TypingHub {
    /// A change takes effect at the next key. Engine options and overrides wait for the next word.
    public var settings: SessionSettings
    public let environment: any TypingEnvironment
    public let diagnostics: Diagnostics
    public let profiles: ProfileTable
    public let lexicon: any Lexicon

    /// Called after the language changed, with the app it was changed in.
    public var onLanguageChange: ((Language, _ bundleID: String?, LanguageChangeReason) -> Void)?
    /// Called when the user flipped a finished word: its keys in lower case, and the reading to remember.
    public var onLearn: ((_ keys: String, Verdict) -> Void)?

    /// Kept until the process ends and never saved, so a wrong verdict heals itself.
    private(set) var provenApps: Set<BundleID> = []
    private(set) var refusedApps: Set<BundleID> = []

    public init(settings: SessionSettings = SessionSettings(), environment: any TypingEnvironment,
                diagnostics: Diagnostics = Diagnostics(), profiles: ProfileTable = .builtIn,
                lexicon: any Lexicon = CoreLexicon.shared) {
        self.settings = settings
        self.environment = environment
        self.diagnostics = diagnostics
        self.profiles = profiles
        self.lexicon = lexicon
    }

    /// For the menu and the status item. Sessions call it for the shortcut.
    public func setLanguage(_ language: Language, bundleID: String?, reason: LanguageChangeReason = .menu) {
        guard language != settings.language else { return }
        settings.language = language
        let app = BundleID(bundleID)
        if settings.remembersLanguagePerApp, reason != .rememberedApp, let app {
            settings.languagePerApp[app.rawValue] = language
        }
        diagnostics.record(.languageChanged(reason), app: app, now: environment.now)
        onLanguageChange?(language, bundleID, reason)
    }

    func applyRememberedLanguage(for app: BundleID?) {
        guard settings.remembersLanguagePerApp, let app, let language = settings.languagePerApp[app.rawValue] else { return }
        setLanguage(language, bundleID: app.rawValue, reason: .rememberedApp)
    }

    func learn(keys: String, isEnglish: Bool) {
        let keys = keys.lowercased()
        let verdict: Verdict = isEnglish ? .english : .vietnamese
        settings.learned[keys] = verdict
        onLearn?(keys, verdict)
    }

    func rememberProof(of app: BundleID?) {
        if let app, !refusedApps.contains(app) { provenApps.insert(app) }
    }

    func refuse(_ app: BundleID?) {
        guard let app else { return }
        provenApps.remove(app)
        refusedApps.insert(app)
    }
}
