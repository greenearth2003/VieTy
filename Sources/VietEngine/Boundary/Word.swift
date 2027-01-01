/// The word being typed: its keys, what the user decided about it, and what is on screen.
struct Word: Sendable {
    enum Pin: Sendable {
        case automatic
        /// Shows its keys. Every letter and digit belongs to it.
        case raw
        /// Shows its composition. No boundary rule may change it.
        case composed
    }

    private(set) var composer: Composer
    private(set) var pin = Pin.automatic
    private(set) var shown = ""
    let place: WordPlace
    /// Set while the screen shows keys although they may compose again (spec 9.1, "held raw"):
    /// the keys that are not on screen. The next key ends the hold.
    private var hiddenKeys: Set<Int>?

    init(options: EngineOptions, place: WordPlace = WordPlace()) {
        composer = Composer(options: options)
        self.place = place
    }

    var isEmpty: Bool { composer.keys.isEmpty }
    var rawText: String { composer.rawText }

    /// Keys typed into a word pinned raw are only recorded, so its composition must be caught up on.
    mutating func recompose() { composer = composer.recomposed() }

    // MARK: Keys

    /// Returns false, changing nothing, if the character ends the word (spec section 4).
    mutating func accept(_ character: Character, origin: KeyOrigin) -> Bool {
        guard let key = Key(character) else { return false }
        if pin == .raw {
            composer.keys.append(key)
            // If the word is flipped back, a keypad digit still must not set a mark.
            if origin == .keypad, key.isDigit { composer.literalKeys.insert(composer.keys.count - 1) }
            shown = composer.rawText
            return true
        }
        switch origin {
        case .press:
            guard composer.feed(key) else { return false }
        case .keypad:
            // A keypad digit never sets a mark or tone.
            if key.isDigit, composer.phase != .raw { return false }
            guard composer.feed(key) else { return false }
        case .autoRepeat:
            guard feedRepeated(key) else { return false }
        }
        hiddenKeys = nil
        shown = composer.text
        return true
    }

    /// A held key types itself and is never a mark, a tone or an undo (spec 6.8).
    private mutating func feedRepeated(_ key: Key) -> Bool {
        guard composer.keys.last?.lowered == key.lowered else { return composer.feed(key) }
        if composer.phase == .composing, !composer.lastKeyIsPlainLetter {
            composer = composer.makingLiteral(composer.keys.count - 1)
        }
        return composer.feed(key, isLiteral: true)
    }

    // MARK: Backspace

    /// Makes `shown` exactly one character shorter.
    mutating func deleteLastCharacter() {
        if pin == .raw {
            composer = composer.prefix(composer.keys.count - 1)
            shown = composer.rawText
        } else if hiddenKeys != nil || composer.phase == .raw {
            deleteLastVisibleKey(hidden: hiddenKeys ?? composer.cancelled)
        } else {
            composer = composer.removingLastLetter()
            shown = composer.text
        }
        if isEmpty { self = Word(options: composer.options, place: place) }
    }

    private mutating func deleteLastVisibleKey(hidden: Set<Int>) {
        let visible = composer.keys.indices.filter { !hidden.contains($0) }
        let count = visible.count > 1 ? visible[visible.count - 2] + 1 : 0
        composer = composer.prefix(count)
        let stillHidden = hidden.filter { $0 < count }
        hiddenKeys = stillHidden
        shown = composer.visibleKeys(hiding: stillHidden)
    }

    // MARK: Pins

    /// The word becomes current again with the text that was committed (spec 9.3).
    mutating func reopen(showing text: String, pin: Pin) {
        self.pin = pin
        shown = text
        hiddenKeys = nil
        if pin != .raw, text != composer.text {
            hiddenKeys = text == composer.rawText ? [] : composer.cancelled
        }
    }

    /// Switches between keys and composition (spec section 10). Returns false if both are the same.
    mutating func flip() -> Bool {
        if pin == .raw { recompose() }
        let raw = rawText, composed = composer.text
        guard raw != composed else { return false }
        pin = shown == raw ? .composed : .raw
        shown = pin == .composed ? composed : raw
        hiddenKeys = nil
        return true
    }
}

private extension Composer {
    /// False if the last key was used as a mark or a tone.
    var lastKeyIsPlainLetter: Bool {
        guard let index = keys.indices.last else { return false }
        return letters.contains { letter in
            letter.mark == .none && letter.base == keys[index].lowered && letter.sources.contains(index)
        }
    }
}
