import Foundation
import VietEngine

/// Which language the keys produce. This is a mode inside VieTy, never a macOS input source.
public enum InputMode: String, Sendable, Hashable, CaseIterable {
    case vietnamese = "vi"
    case english = "en"
}

/// The user's choice of how text reaches one app.
public enum DeliveryChoice: String, Sendable, Hashable, CaseIterable {
    case automatic
    /// Without an underline. Skips the proof, never the check before writing.
    case direct
    /// With an underline.
    case marked
    /// VieTy leaves every key alone in this app.
    case off
}

/// Everything the user can set, as documented in docs/architecture.md, section 9.1.
public struct TypingSettings: Sendable, Equatable {
    public var options = EngineOptions()
    public var mode = InputMode.vietnamese
    public var remembersModePerApp = false
    public var modePerApp = AppModeMemory()
    /// Exact bundle ID to choice. An app that is missing uses `.automatic`.
    public var deliveryPerApp: [String: DeliveryChoice] = [:]
    /// nil means the user removed the shortcut.
    public var toggleShortcut: Shortcut? = .defaultToggle
    public var flipShortcut: Shortcut? = .defaultFlip
    /// Raw keys in lower case to the reading the user chose by flipping the finished word.
    public var learnedWords: [String: Language] = [:]
    public var showsStatusItem = true
    /// While this lies in the future, the input method writes events without typed text to the system log.
    public var detailedLogUntil: Date?
    public static let detailedLogDuration: TimeInterval = 600

    public init() {}

    public func delivery(for bundleID: String) -> DeliveryChoice { deliveryPerApp[bundleID] ?? .automatic }

    /// For `Engine.learned`.
    public var learnedVerdicts: [String: Verdict] {
        learnedWords.mapValues { $0 == .english ? .english : .vietnamese }
    }
}

/// The mode last chosen in each app, newest first.
public struct AppModeMemory: Sendable, Equatable {
    public struct Entry: Sendable, Equatable {
        public let bundleID: String
        public let mode: InputMode

        public init(bundleID: String, mode: InputMode) {
            self.bundleID = bundleID
            self.mode = mode
        }
    }

    public static let limit = 200
    public private(set) var entries: [Entry] = []

    public init() {}

    /// Keeps the first entry for each app and at most `limit` entries.
    public init(newestFirst entries: [Entry]) {
        var seen = Set<String>()
        self.entries = Array(entries.filter { seen.insert($0.bundleID).inserted }.prefix(Self.limit))
    }

    public subscript(bundleID: String) -> InputMode? {
        entries.first { $0.bundleID == bundleID }?.mode
    }

    public mutating func remember(_ mode: InputMode, for bundleID: String) {
        self = AppModeMemory(newestFirst: [Entry(bundleID: bundleID, mode: mode)] + entries)
    }

    public mutating func forgetAll() { entries = [] }
}
