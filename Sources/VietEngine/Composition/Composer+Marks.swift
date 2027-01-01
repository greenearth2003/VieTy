/// Tone and mark keys (spec section 6). A mark is accepted only if the word can still become a syllable.
extension Composer {
    mutating func applyTelex(_ press: Press) -> KeyUse {
        switch press.key {
        case UInt8(ascii: "s"): applyTone(.acute, press)
        case UInt8(ascii: "f"): applyTone(.grave, press)
        case UInt8(ascii: "r"): applyTone(.hook, press)
        case UInt8(ascii: "x"): applyTone(.tilde, press)
        case UInt8(ascii: "j"): applyTone(.dot, press)
        case UInt8(ascii: "z"): clearTone(press)
        case .a, .e, .o: applyCircumflex(to: [press.key], press)
        case .w: applyTelexW(press)
        case .d: applyStroke(press)
        default: .unused
        }
    }

    mutating func applyVNI(_ press: Press) -> KeyUse {
        switch press.key {
        case UInt8(ascii: "1"): applyTone(.acute, press)
        case UInt8(ascii: "2"): applyTone(.grave, press)
        case UInt8(ascii: "3"): applyTone(.hook, press)
        case UInt8(ascii: "4"): applyTone(.tilde, press)
        case UInt8(ascii: "5"): applyTone(.dot, press)
        case UInt8(ascii: "0"): clearTone(press)
        case UInt8(ascii: "6"): applyCircumflex(to: [.a, .e, .o], press)
        case UInt8(ascii: "7"): applyHorn(press, alsoBreve: false)
        case UInt8(ascii: "8"): applyHornOrBreve(to: [.a], press)
        case UInt8(ascii: "9"): applyStroke(press)
        default: .unused
        }
    }

    // MARK: Tone

    private mutating func applyTone(_ new: Tone, _ press: Press) -> KeyUse {
        guard TonePlacement.nucleus(of: letters) != nil else { return .unused }
        if new == tone {
            undoTone(press)
            return .undo
        }
        guard grammar.isPlausible(letters, tone: new) else { return .unused }
        if !toneKeys.isEmpty { isLoose = true }
        tone = new
        toneKeys.append(press.index)
        return .applied
    }

    private mutating func clearTone(_ press: Press) -> KeyUse {
        guard tone != .none else { return .unused }
        tone = .none
        toneKeys.append(press.index)
        return .applied
    }

    // MARK: Marks

    /// Fails and changes nothing if the result is not plausible.
    private mutating func setMark(_ mark: Mark, at index: Int, _ press: Press) -> Bool {
        var changed = letters
        changed[index].mark = mark
        changed[index].sources.append(press.index)
        return accept(changed, lastChanged: index)
    }

    private mutating func accept(_ changed: [Letter], lastChanged index: Int) -> Bool {
        let normalised = HornPair.normalised(changed)
        guard grammar.isPlausible(normalised, tone: tone) else { return false }
        if index != letters.count - 1 || !toneKeys.isEmpty { isLoose = true }
        letters = normalised
        return true
    }

    private mutating func applyCircumflex(to bases: [Key], _ press: Press) -> KeyUse {
        for index in letters.indices.reversed() where bases.contains(letters[index].base) {
            if letters[index].mark == .circumflex {
                undoMark(at: index, press)
                return .undo
            }
            if replaceHornPair(endingAt: index, press) || setMark(.circumflex, at: index, press) { return .applied }
        }
        return .unused
    }

    /// `buow` + `o` gives `buô`: the horn on `u` goes when `o` takes a circumflex.
    private mutating func replaceHornPair(endingAt index: Int, _ press: Press) -> Bool {
        guard let pair = HornPair.index(in: letters), pair + 1 == index,
              letters[pair].mark == .horn, !isStandaloneHorn(letters[pair]) else { return false }
        var changed = letters
        changed[pair].mark = .none
        changed[index].mark = .circumflex
        changed[index].sources.append(press.index)
        return accept(changed, lastChanged: index)
    }

    private mutating func applyTelexW(_ press: Press) -> KeyUse {
        let use = applyHorn(press, alsoBreve: true)
        guard use == .unused, options.standaloneW else { return use }
        let horned = Letter(base: .u, mark: .horn, isUpper: press.isUpper, sources: [press.index])
        guard grammar.isPlausible(letters + [horned], tone: tone) else { return .unused }
        letters.append(horned)
        return .applied
    }

    private mutating func applyHorn(_ press: Press, alsoBreve: Bool) -> KeyUse {
        if let pair = HornPair.index(in: letters) {
            if HornPair.isFinished(letters, at: pair) {
                // `nguwoi` shows `ngươi`: the horn on the o came from the pair, so its own w is not a repeat.
                if letters[pair + 1].sources.count == 1 {
                    letters[pair + 1].sources.append(press.index)
                    if pair + 1 != letters.count - 1 || !toneKeys.isEmpty { isLoose = true }
                    return .applied
                }
                undoHornPair(at: pair, press)
                return .undo
            }
            var changed = letters
            if changed[pair].mark != .horn { changed[pair].sources.append(press.index) }
            changed[pair].mark = .horn
            changed[pair + 1].mark = .horn
            changed[pair + 1].sources.append(press.index)
            if accept(changed, lastChanged: pair + 1) { return .applied }
        }
        return applyHornOrBreve(to: alsoBreve ? [.u, .o, .a] : [.u, .o], press)
    }

    private mutating func applyHornOrBreve(to bases: [Key], _ press: Press) -> KeyUse {
        for index in letters.indices.reversed() where bases.contains(letters[index].base) {
            let isGlideOfQu = letters[index].base == .u && index > 0 && letters[index - 1].base == .q
            if isGlideOfQu { continue }
            let mark = letters[index].base == .a ? Mark.breve : .horn
            if letters[index].mark == mark {
                if isStandaloneHorn(letters[index]) {
                    undoStandaloneHorn(at: index, press)
                } else {
                    undoMark(at: index, press)
                }
                return .undo
            }
            if setMark(mark, at: index, press) { return .applied }
        }
        return .unused
    }

    private mutating func applyStroke(_ press: Press) -> KeyUse {
        if let index = letters.firstIndex(where: { $0.mark == .stroke }) {
            undoMark(at: index, press)
            return .undo
        }
        let hasVowel = letters.contains(where: \.isVowel)
        if letters.first?.base == .d, hasVowel || letters.count == 1 {
            return setMark(.stroke, at: 0, press) ? .applied : .unused
        }
        if !hasVowel, letters.last?.base == .d {
            return setMark(.stroke, at: letters.count - 1, press) ? .applied : .unused
        }
        return .unused
    }

    /// An `ư` typed by `w` alone (option `standaloneW`).
    func isStandaloneHorn(_ letter: Letter) -> Bool {
        letter.base == .u && keys[letter.sources[0]].lowered == .w
    }
}
