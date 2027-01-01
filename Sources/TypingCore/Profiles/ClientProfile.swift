/// How VieTy starts in one app. See docs/architecture.md, section 6.
public struct ClientProfile: Sendable, Hashable {
    public enum Start: Sendable, Hashable {
        /// Known to report its text correctly.
        case proven
        /// Has to prove it first.
        case unknown
        /// Always marked text.
        case marked
        /// Every key goes to the app untouched.
        case passThrough
    }

    public var start: Start
    /// The editor and the terminal of some apps share one bundle ID.
    public var provesEveryWord = false
    /// A replacement also covers a suggestion that is selected after the caret.
    public var coversSuggestion = true
    /// Marked text: the word and the Space after it are written together.
    public var joinsSpace = false

    public init(_ start: Start, provesEveryWord: Bool = false, coversSuggestion: Bool = true,
                joinsSpace: Bool = false) {
        self.start = start
        self.provesEveryWord = provesEveryWord
        self.coversSuggestion = coversSuggestion
        self.joinsSpace = joinsSpace
    }
}

/// The user's choice for one app.
public enum DeliveryOverride: Sendable, Hashable {
    /// Skips the proof, never the check before writing.
    case withoutUnderline
    case withUnderline
    case off
}
