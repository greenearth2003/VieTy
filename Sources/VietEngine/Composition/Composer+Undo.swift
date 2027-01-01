/// Repeating a mark or tone key takes the mark back and types the key once (spec 6.7).
extension Composer {
    mutating func undoTone(_ press: Press) {
        guard toneKeys.count == 1 else {
            // After an override there is no single tone to take back: `carss` gives `cars`.
            cancelled.insert(toneKeys.last!)
            phase = .raw
            return
        }
        let toneKey = toneKeys[0]
        tone = .none
        toneKeys = []
        closeSyllable(removing: [toneKey], press)
    }

    mutating func undoMark(at index: Int, _ press: Press) {
        let markKeys = letters[index].sources.dropFirst().sorted()
        letters[index].removeMark()
        if reopenAsDoubleO(after: index, markKeys, press) { return }
        closeSyllable(removing: markKeys, press)
    }

    mutating func undoHornPair(at index: Int, _ press: Press) {
        // A standalone ư cannot lose its horn and stay a letter.
        if isStandaloneHorn(letters[index]) {
            phase = .raw
            return
        }
        let pair = letters[index...(index + 1)]
        let markKeys = Set(pair.flatMap { $0.sources.dropFirst() }).sorted()
        letters[index].removeMark()
        letters[index + 1].removeMark()
        closeSyllable(removing: markKeys, press)
    }

    mutating func undoStandaloneHorn(at index: Int, _ press: Press) {
        guard toneKeys.isEmpty, index == letters.count - 1 else {
            phase = .raw
            return
        }
        let sources = letters.removeLast().sources
        cancelled.insert(sources[0])
        startTail(Letter(base: press.key, isUpper: keys[sources[0]].isUpper, sources: sources + [press.index]))
    }

    private mutating func closeSyllable(removing markKeys: [Int], _ press: Press) {
        cancelled.insert(markKeys.last ?? press.index)
        startTail(press.letter(sources: markKeys + [press.index]))
    }

    /// `xooong` must give `xoong`: a third `o` leaves two plain ones and the word goes on (spec 6.6).
    private mutating func reopenAsDoubleO(after index: Int, _ markKeys: [Int], _ press: Press) -> Bool {
        guard press.key == .o, index == letters.count - 1 else { return false }
        let second = press.letter(sources: markKeys + [press.index])
        guard grammar.isPlausible(letters + [second], tone: tone) else { return false }
        letters.append(second)
        cancelled.insert(markKeys.last ?? press.index)
        hasFreeO = true
        return true
    }
}
