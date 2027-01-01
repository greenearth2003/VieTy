/// Turns keystrokes into Vietnamese text and keeps English and code intact. See docs/engine-spec.md.
///
/// A value type: copying it is a snapshot. Use one per text client.
public struct Engine: Sendable {
    /// Assigning new options calls reset().
    public var options: EngineOptions { didSet { reset() } }
    public var lexicon: any Lexicon
    /// User choices, keyed by lower-cased raw keys. Persisted by the host. Consulted before the lexicon.
    public var learned: [String: Verdict] = [:]
    public private(set) var context: LanguageContext = .unknown

    private var word: Word
    private var finished: FinishedWord?
    /// Where the next word will start.
    private var place = WordPlace()

    /// A word that one Backspace or the flip key can still reach.
    private struct FinishedWord: Sendable {
        var word: Word
        var text: String
        var separator: Character
        var contextBefore: LanguageContext
        var pin: Word.Pin
    }

    public init(options: EngineOptions = EngineOptions(), lexicon: any Lexicon = CoreLexicon.shared) {
        self.options = options
        self.lexicon = lexicon
        word = Word(options: options)
    }

    /// True while the current word holds at least one key.
    public var isComposing: Bool { !word.isEmpty }
    /// Exactly what the host must have on screen for the current word. NFC.
    public var currentText: String { word.shown }
    /// The raw keys of the current word, original case.
    public var currentKeys: String { word.rawText }

    /// The pure function: keys + options -> display. nil if any character is a word boundary.
    public static func compose(_ keys: String, options: EngineOptions = EngineOptions()) -> Composition? {
        var composer = Composer(options: options)
        for character in keys {
            guard let key = Key(character), composer.feed(key) else { return nil }
        }
        return Composition(text: composer.text, isLegalSyllable: composer.isComplete,
                           isLiteral: composer.phase == .raw, hasUndo: composer.hasUndo)
    }
}

// MARK: - Keys

extension Engine {
    /// One printable character, or "\n", "\r", "\t". Never call it for keys held with Command or Control.
    /// Send every letter, main-row digit and keypad digit here, in both methods. The engine decides what a digit means.
    public mutating func handle(_ character: Character, origin: KeyOrigin = .press) -> EngineOutput {
        let before = word.shown
        if !isComposing { word = Word(options: options, place: place) }
        if word.accept(character, origin: origin) {
            finished = nil
            return EngineOutput(edit: TextEdit(from: before, to: word.shown), key: .consume)
        }

        var output = EngineOutput(key: .passThrough)
        if isComposing {
            place = word.place
            output = finishWord(at: character)
        } else {
            finished = nil
        }
        place.append(character, after: output.committed?.text)
        if JoiningCharacters.endsLine(character) {
            context = .unknown
        } else if JoiningCharacters.endsSentence(character) {
            // The next sentence is probably in the same language, but an English phrase ends here.
            context.inEnglishPhrase = false
        }
        return output
    }

    /// Ends the word without a separator (arrow keys, Escape, Command shortcuts) and applies section 8.
    public mutating func commit() -> EngineOutput {
        let output = isComposing ? finishWord(at: nil) : EngineOutput(key: .passThrough)
        finished = nil
        place = WordPlace()
        return output
    }

    /// Forgets everything without producing an edit (mouse click, focus change, failed text check).
    public mutating func reset() {
        word = Word(options: options)
        finished = nil
        place = WordPlace()
        context = .unknown
    }

    private mutating func finishWord(at boundary: Character?) -> EngineOutput {
        if word.pin == .raw { word.recompose() }
        let resolver = BoundaryResolver(options: options, lexicon: lexicon, learned: learned, context: context)
        let resolution = resolver.resolve(word, boundary: boundary)
        let composed = word.composer.text
        let output = EngineOutput(
            edit: TextEdit(from: word.shown, to: resolution.text),
            key: .passThrough,
            committed: CommittedWord(keys: word.rawText, text: resolution.text, composed: composed,
                                     restored: resolution.text != composed))

        finished = nil
        if let boundary, boundary != "\t", !JoiningCharacters.endsLine(boundary), !resolution.isMixed {
            finished = FinishedWord(word: word, text: resolution.text, separator: boundary,
                                    contextBefore: context, pin: resolution.pin)
        }
        context = resolver.contextAfter(word, committedAs: resolution.text)
        word = Word(options: options)
        return output
    }
}

// MARK: - Backspace and the flip key

extension Engine {
    /// Inside a word, currentText always becomes exactly one character shorter.
    public mutating func backspace() -> EngineOutput {
        guard isComposing else {
            place = WordPlace()
            if let last = finished {
                // The app deletes the separator and the word is current again.
                word = last.word
                word.reopen(showing: last.text, pin: last.pin)
                context = last.contextBefore
                finished = nil
            }
            return EngineOutput(key: .passThrough)
        }
        let before = word.shown
        word.deleteLastCharacter()
        if !isComposing { place = word.place }
        return EngineOutput(edit: TextEdit(from: before, to: word.shown), key: .consume)
    }

    /// The flip key: raw keys <-> Vietnamese, for the current word or the word just finished.
    public mutating func toggleRaw() -> EngineOutput {
        guard isComposing else { return flipFinishedWord() }
        let before = word.shown
        guard word.flip() else { return EngineOutput(key: .passThrough) }
        return EngineOutput(edit: TextEdit(from: before, to: word.shown), key: .consume)
    }

    private mutating func flipFinishedWord() -> EngineOutput {
        guard var last = finished else { return EngineOutput(key: .passThrough) }
        let before = last.text
        let raw = last.word.rawText, composed = last.word.composer.text
        guard raw != composed else { return EngineOutput(key: .passThrough) }

        let showsComposed = before == raw
        last.text = showsComposed ? composed : raw
        last.pin = showsComposed ? .composed : .raw
        finished = last
        context = showsComposed
            ? LanguageContext(last: .vietnamese)
            : LanguageContext(last: .english, inEnglishPhrase: last.contextBefore.inEnglishPhrase
                || lexicon.isEnglishFunctionWord(raw.lowercased()))

        let separator = String(last.separator)
        return EngineOutput(
            edit: TextEdit(from: before + separator, to: last.text + separator),
            key: .consume,
            committed: CommittedWord(keys: raw, text: last.text, composed: composed, restored: !showsComposed))
    }
}
