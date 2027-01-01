/// Folds the keys of one word into letters, tone and tail (spec sections 5 to 7).
/// Feeding keys one at a time always gives the same state as replaying all of them.
struct Composer: Sendable {
    enum Phase: Equatable, Sendable {
        case composing
        /// The syllable is closed and only this key may repeat after it.
        case tail(Key)
        /// The word cannot be Vietnamese and shows its keys.
        case raw
    }

    /// One key press while it is being applied.
    struct Press {
        var key: Key
        var isUpper: Bool
        var index: Int

        func letter(sources: [Int]? = nil) -> Letter {
            Letter(base: key, isUpper: isUpper, sources: sources ?? [index])
        }
    }

    enum KeyUse { case unused, applied, undo }

    let options: EngineOptions
    let grammar: SyllableGrammar

    var keys: [Key] = []
    var letters: [Letter] = []
    var tone = Tone.none
    /// Every key that set, replaced or cleared the tone.
    var toneKeys: [Int] = []
    var tail: [Letter] = []
    var phase = Phase.composing
    /// Mark or tone keys used up by an undo.
    var cancelled: Set<Int> = []
    /// ô was undone in an oo word (`xoong`), so the next `o` is a plain letter.
    var hasFreeO = false
    /// Held keys, which only type themselves.
    var literalKeys: Set<Int> = []
    /// Capitals that follow a small letter only because Backspace removed the keys between them.
    private var joinedCapitals: Set<Int> = []
    /// Marks were typed in an unusual order: weak evidence for English.
    var isLoose = false

    init(options: EngineOptions) {
        self.options = options
        grammar = .matching(options)
    }
}

// MARK: - Feeding keys

extension Composer {
    /// Returns false if the key does not belong to the word. Only digits can be refused.
    mutating func feed(_ key: Key, isLiteral: Bool = false) -> Bool {
        if isLiteral {
            feedLiteral(key)
            return true
        }
        if key.isDigit { return feedDigit(key) }
        feedLetter(key)
        return true
    }

    private mutating func record(_ key: Key) -> Press {
        keys.append(key)
        return Press(key: key.lowered, isUpper: key.isUpper, index: keys.count - 1)
    }

    private mutating func feedLiteral(_ key: Key) {
        let press = record(key)
        literalKeys.insert(press.index)
        switch phase {
        case .composing: startTail(press.letter())
        case .tail(press.key): tail.append(press.letter())
        case .tail, .raw: phase = .raw
        }
    }

    private mutating func feedDigit(_ key: Key) -> Bool {
        switch phase {
        case .raw:
            guard cancelled.isEmpty else { return false }
            keys.append(key)
            return true
        case .tail(let repeated):
            guard key == repeated else { return false }
            tail.append(record(key).letter())
            return true
        case .composing:
            guard options.method == .vni, !keys.isEmpty else { return false }
            let press = record(key)
            if applyVNI(press) == .unused {
                keys.removeLast()
                return false
            }
            return true
        }
    }

    private mutating func feedLetter(_ key: Key) {
        let isCaseBreak = key.isUpper && (keys.last?.isLower ?? false) && !joinedCapitals.contains(keys.count)
        switch phase {
        case .raw:
            keys.append(key)
        case .tail(let repeated):
            let press = record(key)
            if isCaseBreak {
                becomeRawKeys()
            } else if press.key == repeated {
                tail.append(press.letter())
            } else {
                phase = .raw
            }
        case .composing:
            let before = isCaseBreak ? self : nil
            let press = record(key)
            let isPlainO = hasFreeO && press.key == .o
            let use = isPlainO || options.method == .vni ? .unused : applyTelex(press)
            // `asString`, `isActive`: an inner capital is code, unless it sets a mark as in `VieetJ`.
            if let before, use != .applied, !isPlainO {
                self = before
                keys.append(key)
                becomeRawKeys()
            } else if use == .unused {
                append(press)
            }
        }
    }

    private mutating func becomeRawKeys() {
        phase = .raw
        cancelled = []
    }

    private mutating func append(_ press: Press) {
        let longer = HornPair.normalised(letters + [press.letter()])
        if grammar.isPlausible(longer, tone: tone) {
            letters = longer
        } else if isComplete, letters.last?.base == press.key {
            startTail(press.letter())
        } else {
            phase = .raw
        }
    }

    mutating func startTail(_ letter: Letter) {
        tail = [letter]
        phase = .tail(letter.base)
    }
}

// MARK: - Reading the result

extension Composer {
    /// Spec 5.6. In a stretch this describes the syllable before it.
    var isComplete: Bool { phase != .raw && grammar.isComplete(letters, tone: tone) }

    var hasUndo: Bool { !cancelled.isEmpty }

    /// All keys, in original case.
    var rawText: String { String(keys: keys) }

    /// The keys without those used up by an undo.
    var literalText: String { visibleKeys(hiding: cancelled) }

    func visibleKeys(hiding hidden: Set<Int>) -> String {
        hidden.isEmpty ? rawText : String(keys: keys.indices.lazy.filter { !hidden.contains($0) }.map { keys[$0] })
    }

    var text: String {
        if phase == .raw { return literalText }
        let toneIndex = tone == .none ? nil : TonePlacement.index(in: letters, style: options.toneStyle)
        var result = ""
        for (index, letter) in letters.enumerated() {
            result.unicodeScalars.append(letter.scalar(tone: index == toneIndex ? tone : .none))
        }
        for letter in tail { result.unicodeScalars.append(letter.scalar()) }
        return result
    }
}

// MARK: - Composing again

extension Composer {
    /// The same keys composed from the start. Needed after keys were only recorded (a word pinned raw).
    func recomposed() -> Composer { keeping(Array(keys.indices)) }

    /// The first `count` keys, composed again.
    func prefix(_ count: Int) -> Composer { keeping(Array(keys.indices.prefix(count))) }

    /// The same keys, with one more of them typing only itself.
    func makingLiteral(_ index: Int) -> Composer {
        var copy = self
        copy.literalKeys.insert(index)
        return copy.recomposed()
    }

    /// The word without its last displayed letter and the keys that made it (spec 9.1).
    /// Not for phase `raw`, where the screen shows keys.
    func removingLastLetter() -> Composer {
        var dropped: Set<Int>
        if let last = tail.last {
            dropped = Set(last.sources)
        } else if let last = letters.last {
            let rest = Array(letters.dropLast())
            dropped = Set(last.sources)
            for letter in rest where letter.mark != .none { dropped.subtract(letter.sources) }
            if TonePlacement.nucleus(of: rest) == nil { dropped.formUnion(toneKeys) }
        } else {
            return self
        }
        return keeping(keys.indices.filter { !dropped.contains($0) })
    }

    private func keeping(_ indexes: [Int]) -> Composer {
        var result = Composer(options: options)
        for (new, old) in indexes.enumerated() {
            let lostNeighbour = new > 0 && indexes[new - 1] != old - 1 && !keys[old - 1].isLower
            if lostNeighbour || joinedCapitals.contains(old) { result.joinedCapitals.insert(new) }

            if result.feed(keys[old], isLiteral: literalKeys.contains(old)) { continue }
            // A word pinned raw takes every digit, also one that has no use here. No key may be lost.
            result.keys.append(keys[old])
            result.becomeRawKeys()
        }
        return result
    }
}
