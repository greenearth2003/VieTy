/// Decides what a finished word becomes (spec section 8).
struct BoundaryResolver {
    struct Resolution {
        var text: String
        /// How the word behaves if Backspace reopens it.
        var pin: Word.Pin
        /// Composed letters followed by digits (`năm2024`): neither keys nor composition.
        var isMixed = false
    }

    let options: EngineOptions
    let lexicon: any Lexicon
    let learned: [String: Verdict]
    let context: LanguageContext

    private var isFull: Bool { options.restore == .full }

    /// `boundary` is nil if the word ends without a character.
    func resolve(_ word: Word, boundary: Character?) -> Resolution {
        let composer = word.composer
        let raw = Resolution(text: word.rawText, pin: .raw)
        switch word.pin {
        case .raw: return raw
        case .composed: return Resolution(text: composer.text, pin: .composed)
        case .automatic: break
        }

        let composed = Resolution(text: composer.text, pin: .automatic)
        // Unfinished words return to their keys but may compose again after Backspace.
        let unfinished = Resolution(text: raw.text, pin: .automatic)
        if composed.text == raw.text { return unfinished }

        let lowered = raw.text.lowercased()
        if isFull, word.place.isInLink { return raw }
        if isFull {
            switch learned[lowered] {
            case .english: return raw
            case .vietnamese: return composed
            case .preferEnglish, .preferVietnamese, nil: break
            }
        }
        if options.restore == .off { return composed }
        if isFull, isShortForm(lowered, boundary: boundary) { return raw }
        if options.method == .vni, isFull {
            if isCode(word, boundary: boundary) { return raw }
            if let number = resolveNumber(composer, boundary: boundary) { return number }
        }

        if composer.hasUndo {
            if isFull, lexicon.isEnglish(lowered) { return raw }
            if composer.phase == .composing, !composer.isComplete {
                return Resolution(text: composer.literalText, pin: .automatic)
            }
            return composed
        }
        if case .tail = composer.phase {
            return isFull && lexicon.isEnglish(lowered) ? raw : composed
        }
        if !composer.isComplete { return unfinished }
        guard isFull, let verdict = verdict(of: word, lowered: lowered) else { return composed }
        let isAdjacent = word.place.isJoined || (boundary.map(JoiningCharacters.joinsPreviousWord) ?? false)
        return prefersKeys(verdict, isAdjacent: isAdjacent) ? raw : composed
    }

    /// `isn`, `didn`, `doesn`, `hasn` are Vietnamese syllables, but not before `'t`. The same goes for `w/o`.
    private func isShortForm(_ lowered: String, boundary: Character?) -> Bool {
        switch boundary {
        case "'", "\u{2019}": lexicon.verdict(forKeys: lowered + "'") == .english
        case "/": lexicon.verdict(forKeys: lowered + "/") == .english
        default: false
        }
    }

    /// VNI digits after all the letters that are part of a name and not marks (spec section 7).
    private func isCode(_ word: Word, boundary: Character?) -> Bool {
        let keys = word.composer.keys
        let start = Self.startOfFinalDigits(keys)
        guard start > 0, start < keys.count, !keys[..<start].contains(where: \.isDigit) else { return false }
        // `hoa1@gmail.com`, `user_hoa1`.
        if boundary == "@" || word.place.isInIdentifier { return true }
        // `thang11`: the second 1 would take the first one back, and a digit would be lost.
        if word.composer.hasUndo { return true }

        guard start == 1, let letter = word.composer.letters.first, letter.isVowel else { return false }
        // `12A1`.
        if word.place.isAfterDigit { return true }
        // `A4`, `E5`, `U17`, but not `O73` for `Ở`.
        guard letter.isUpper else { return false }
        let hasUnusualOrder = word.composer.isLoose && [.a, .e, .u].contains(letter.base)
        return hasUnusualOrder || !Self.capitalWords.contains(word.composer.text)
    }

    /// The Vietnamese words of one letter that start a sentence or stand in a name, as in `Châu Á`.
    private static let capitalWords: Set<String> = [
        "Á", "À", "Ả", "Ê", "Ế", "Ì", "Ỉ", "Ô", "Ồ", "Ố", "Ổ", "Ơ", "Ờ", "Ớ", "Ở", "Ợ", "Ú", "Ù", "Ủ", "Ư", "Ừ", "Ứ", "Ý", "Ỷ",
    ]

    private static func startOfFinalDigits(_ keys: [Key]) -> Int {
        keys.lastIndex { !$0.isDigit }.map { $0 + 1 } ?? 0
    }

    /// VNI digits that are a number and not marks (spec section 7): `bai10`, `na8m2024`.
    private func resolveNumber(_ composer: Composer, boundary: Character?) -> Resolution? {
        guard composer.phase == .composing, !composer.hasUndo else { return nil }
        let keys = composer.keys
        let start = Self.startOfFinalDigits(keys)
        let run = keys[start...]
        guard !run.isEmpty else { return nil }

        let hasInnerZero = run.dropFirst().contains(UInt8(ascii: "0"))
        let toneDigits = run.count { $0 <= UInt8(ascii: "5") }
        let continues = boundary.map(JoiningCharacters.isDigit) ?? false
        let hasEarlierDigit = keys[..<start].contains(where: \.isDigit)
        guard hasInnerZero || toneDigits >= 3 || (continues && !hasEarlierDigit) else { return nil }

        let text = composer.prefix(start).text + String(keys: run)
        return Resolution(text: text, pin: .raw, isMixed: text != composer.rawText)
    }

    private func verdict(of word: Word, lowered: String) -> Verdict? {
        let raw = word.rawText
        if let previous = word.place.previousWord?.lowercased(),
           let verdict = lexicon.verdict(forKeys: previous + " " + raw) ?? lexicon.verdict(forKeys: previous + " " + lowered) {
            return verdict
        }
        if let verdict = lexicon.verdict(forKeys: raw) ?? lexicon.verdict(forKeys: lowered) { return verdict }
        guard lexicon.isEnglish(lowered) else { return nil }
        return word.composer.isLoose ? .preferEnglish : .preferVietnamese
    }

    private func prefersKeys(_ verdict: Verdict, isAdjacent: Bool) -> Bool {
        switch verdict {
        case .english: true
        case .preferEnglish: isAdjacent || context.last != .vietnamese
        case .preferVietnamese: isAdjacent || context.inEnglishPhrase
        case .vietnamese: false
        }
    }

    /// The context after a word was committed as `text` (spec 8.2).
    func contextAfter(_ word: Word, committedAs text: String) -> LanguageContext {
        let lowered = text.lowercased()
        if !text.utf8.allSatisfy({ $0 < 0x80 }) || lexicon.isPlainVietnamese(lowered) {
            return LanguageContext(last: .vietnamese)
        }
        // `Trà My`: also a name.
        if text == "My", context.last == .vietnamese { return LanguageContext(last: .vietnamese) }
        if lexicon.isEnglishFunctionWord(lowered) {
            return LanguageContext(last: .english, inEnglishPhrase: true)
        }
        let isForeign = !word.composer.isComplete && text.utf8.count >= 2 && lowered.contains(where: "aeiouy".contains)
        if isForeign || text != word.composer.text || lexicon.verdict(forKeys: lowered) == .english {
            return LanguageContext(last: .english, inEnglishPhrase: context.inEnglishPhrase)
        }
        return context
    }
}

/// Characters that say something about the words next to them.
enum JoiningCharacters {
    /// The word before is probably code: `max1`, `list@`, `car_`. So is the word after: `@last`, `1max`.
    static func joinsPreviousWord(_ character: Character) -> Bool {
        switch character {
        case "_", "@", "\\", "#", "=": true
        default: isDigit(character)
        }
    }

    static func isDigit(_ character: Character) -> Bool { character >= "0" && character <= "9" }

    static func endsSentence(_ character: Character) -> Bool {
        character == "." || character == "!" || character == "?"
    }

    static func endsLine(_ character: Character) -> Bool {
        character == "\n" || character == "\r" || character == "\r\n"
    }
}
