/// How the keys of one word reach the app.
public enum WordMode: Sendable, Hashable { case direct, marked }

public enum ModeReason: Sendable, Hashable {
    case provenField, userChoice, appProfile, refusedField, caretAtStart, placeholderAnswer, unreadableText, caretNotSettled
}

public enum Trust: Sendable, Hashable { case unknown, proven, refused }

public enum ProofResult: Sendable, Hashable {
    case readText, appProfile, userChoice, rememberedApp
    case noDocumentAccess, noCaret, unreadableText, placeholderAnswer, failedCheck, ignoredReplacement, slowAnswer
}

public enum ReplacementOutcome: Sendable, Hashable {
    /// The app showed our latest text.
    case matched
    /// The app still showed an older text of the same word.
    case stale
    /// The text check failed and the rest of the word stays as typed.
    case dropped
    case noCaret
}

public enum ClientCall: Sendable, Hashable {
    case documentAccess, selection, text, insert, setMarked
    var isRead: Bool { self != .insert && self != .setMarked }
}

public enum LanguageChangeReason: Sendable, Hashable { case shortcut, menu, rememberedApp }

/// Everything VieTy may record about typing. No case can carry characters, key codes, lengths or positions.
public enum DiagnosticEvent: Sendable, Hashable {
    case activated(trust: Trust)
    case modeChosen(WordMode, reason: ModeReason)
    case replacement(ReplacementOutcome, microseconds: Int)
    case trustChanged(from: Trust, to: Trust, ProofResult)
    case slowClient(call: ClientCall, milliseconds: Int)
    case languageChanged(LanguageChangeReason)
}
