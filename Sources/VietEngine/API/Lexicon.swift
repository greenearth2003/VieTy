public enum Language: String, Sendable, Hashable, Codable { case vietnamese, english }

/// What the words before the current one say about the language. Kept in memory only.
public struct LanguageContext: Sendable, Hashable {
    public var last: Language?
    public var inEnglishPhrase: Bool

    public init(last: Language? = nil, inEnglishPhrase: Bool = false) {
        self.last = last
        self.inEnglishPhrase = inEnglishPhrase
    }

    public static let unknown = LanguageContext()
}

/// Which reading wins when the raw keys are legal in both languages.
public enum Verdict: String, Sendable, Hashable, Codable { case english, preferEnglish, preferVietnamese, vietnamese }

public protocol Lexicon: Sendable {
    /// Asked with the keys as typed, then in lower case. Both are first asked after the previous word (`xe bus`).
    /// For short forms it is asked with the character that follows (`isn'`, `w/`).
    func verdict(forKeys keys: String) -> Verdict?
    /// The other three functions get lower-case text.
    func isEnglish(_ word: String) -> Bool
    func isEnglishFunctionWord(_ word: String) -> Bool
    func isPlainVietnamese(_ word: String) -> Bool
}
