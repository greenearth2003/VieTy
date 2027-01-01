/// Answers whether letters form a syllable (spec 5.6) or can still become one (spec 5.5).
struct SyllableGrammar: Sendable {
    let syllables: Set<PackedSpelling>
    let prefixes: Set<PackedSpelling>

    static let standard = SyllableGrammar(informalOnsets: false)
    static let informal = SyllableGrammar(informalOnsets: true)

    static func matching(_ options: EngineOptions) -> SyllableGrammar {
        options.informalOnsets ? .informal : .standard
    }

    init(informalOnsets: Bool) {
        let all = SyllableTables.syllables(informalOnsets: informalOnsets)
        syllables = Set(all.map(PackedSpelling.init(syllable:)))
        prefixes = Set(all.flatMap(PackedSpelling.prefixVariants(of:)))
    }

    /// A word without a vowel is always plausible, so abbreviations such as `đt` and `NĐ` stay.
    func isPlausible(_ letters: [Letter], tone: Tone) -> Bool {
        guard letters.contains(where: \.isVowel) else { return true }
        guard let spelling = PackedSpelling(letters), prefixes.contains(spelling) else { return false }
        switch tone {
        case .grave, .hook, .tilde: return !Coda(of: letters).isStop
        case .none, .acute, .dot: return true
        }
    }

    func isComplete(_ letters: [Letter], tone: Tone) -> Bool {
        guard letters.contains(where: \.isVowel) else { return true }
        guard contains(letters) || contains(withoutRepeatedVowel(letters)) else { return false }
        switch Coda(of: letters) {
        case .open: return true
        case .stop: return tone == .acute || tone == .dot
        case .k: return tone == .acute || tone == .dot || tone == .none
        }
    }

    private func contains(_ letters: some Collection<Letter>) -> Bool {
        PackedSpelling(letters).map(syllables.contains) ?? false
    }

    /// `đùu` counts as `đù`: a plain final vowel may be held for emphasis.
    private func withoutRepeatedVowel(_ letters: [Letter]) -> ArraySlice<Letter> {
        var result = letters[...]
        while let last = result.last, last.isVowel, last.mark == .none,
              let previous = result.dropLast().last, previous.base == last.base, previous.mark == .none {
            result.removeLast()
        }
        return result
    }
}

/// The consonants after the last vowel, as far as tones care: stop codas take only sắc and nặng.
enum Coda {
    case open, stop, k

    var isStop: Bool { self != .open }

    init(of letters: [Letter]) {
        let start = letters.lastIndex(where: \.isVowel).map { $0 + 1 } ?? letters.startIndex
        let coda = letters[start...]
        guard start > letters.startIndex, let first = coda.first, first.mark == .none else { self = .open; return }
        switch (coda.count, first.base) {
        case (1, .p), (1, .t), (1, .c): self = .stop
        case (1, .k): self = .k
        case (2, .c) where coda.last!.base == .h: self = .stop
        default: self = .open
        }
    }
}
