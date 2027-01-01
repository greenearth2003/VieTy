/// The lexicon that ships with the library.
public struct CoreLexicon: Lexicon {
    public static let shared = CoreLexicon()

    private let verdicts: [String: Verdict]
    private let english: Set<String>
    private let functionWords: Set<String>
    private let plainVietnamese: Set<String>

    /// Undone on purpose when typed `ass`, `hiss`, `iff`: they must give `as`, `his`, `if`.
    static let neverEnglish: Set<String> = ["ass", "hiss", "iff", "buss", "poss"]

    public init() {
        var verdicts: [String: Verdict] = [:]
        for (list, verdict) in [(CoreLexiconWords.english, Verdict.english),
                                (CoreLexiconWords.preferEnglish, .preferEnglish),
                                (CoreLexiconWords.preferVietnamese, .preferVietnamese),
                                (CoreLexiconWords.vietnamese, .vietnamese)] {
            for word in Self.words(list) { verdicts[word] = verdict }
        }
        for line in CoreLexiconWords.englishAfter.split(separator: "\n") {
            let parts = line.split(separator: ":")
            for previous in Self.words(String(parts[1])) {
                for keys in Self.words(String(parts[0])) { verdicts[previous + " " + keys] = .english }
            }
        }
        self.verdicts = verdicts
        english = Set(Self.words(CoreLexiconWords.listedEnglish) + Self.words(GeneratedEnglish.words))
            .subtracting(Self.neverEnglish)
        functionWords = Set(Self.words(CoreLexiconWords.englishFunctionWords))
        plainVietnamese = Set(Self.words(CoreLexiconWords.plainVietnamese))
    }

    public func verdict(forKeys keys: String) -> Verdict? { verdicts[keys] }
    public func isEnglish(_ word: String) -> Bool { english.contains(word) }
    public func isEnglishFunctionWord(_ word: String) -> Bool { functionWords.contains(word) }
    public func isPlainVietnamese(_ word: String) -> Bool { plainVietnamese.contains(word) }

    static func words(_ list: String) -> [String] {
        list.split(whereSeparator: \.isWhitespace).map(String.init)
    }
}
