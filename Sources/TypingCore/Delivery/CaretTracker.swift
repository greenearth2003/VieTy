import Foundation

/// Knows where the caret must be after everything VieTy and the user's keys did, without asking the app.
///
/// An app that answers late reports old positions. A replacement computed from one of those would hit text that is
/// not ours, so positions come from here, and the app's report is only compared with them.
struct CaretTracker {
    /// No app is known to report an old caret for longer than this.
    static let longestDelay: TimeInterval = 1

    /// What an up-to-date app has before the caret: a word, and up to two characters typed after it.
    struct Requirement {
        fileprivate(set) var text: String
        fileprivate let wordLength: Int
        /// The character before `text` is the one before the word, and must not be a letter.
        var startsWithWord: Bool { text.count <= wordLength + 1 }

        init(word: String) {
            text = word
            wordLength = word.count
        }
    }

    /// nil until a caret was read in this activation.
    private(set) var expected: Int?
    /// False after a pause: then the next report replaces `expected`, which is only a hint.
    private(set) var isKnown = false
    /// Return, an arrow or a click: the caret went somewhere else, and `expected` is where it no longer is.
    private var hasLeft = false
    /// Where the caret has been lately, and until when. A slow app can still report each of these places.
    private var trail: [(position: Int, until: TimeInterval)] = []
    /// The caret changed in a way that a slow app reports late, and no report has confirmed it yet.
    private var isWaiting = false
    /// Nothing is known, and a report made now could be outdated. Only a pause or `acceptDoubtfulStart` ends this.
    private var isLost = false
    /// Where the app reported the start of the open marked word, if that was not where it had to be.
    private(set) var doubtfulStart: Int?
    /// The caret has just been near `doubtfulStart`, so it may well be an outdated report.
    private var isDoubtOutdated = false
    /// An app that is exactly one word late looks up to date if both words are the same.
    private var previousWord = ""
    private(set) var requirement: Requirement?

    /// Takes over a report. The app is up to date.
    private mutating func learn(_ reported: Int) {
        expected = reported
        isKnown = true
        hasLeft = false
        isWaiting = false
        isLost = false
        doubtfulStart = nil
    }

    /// True at the first key after a pause or after the caret left. Whatever is typed next makes a report ambiguous.
    var wantsReport: Bool { !isLost && (!isKnown || (hasLeft && !isWaiting)) }

    mutating func takeReport(_ reported: Int) {
        if agrees(with: reported) { learn(reported) } else { isWaiting = true }
    }

    /// For keys that must not wait for the app: without a known position, nothing could recognise an outdated one.
    mutating func loseIfUnknown() { if !isKnown { lose() } }

    // MARK: Comparing

    /// Compares the reported caret where a new word starts. False means that it cannot be trusted yet.
    /// `isTextCurrent` is asked only if the position is right.
    mutating func settle(at reported: Int, isTextCurrent: () -> Bool) -> Bool {
        if agrees(with: reported), isTextCurrent() {
            learn(reported)
            return true
        }
        doubtfulStart = reported
        isDoubtOutdated = expected.map { isBetweenPlaces(reported, including: $0) } ?? false
        return false
    }

    /// The app shows the open marked word, and its caret moved by exactly that word. So it is up to date, and it
    /// was right about the start too: it had changed something itself, such as an autocorrected word.
    /// One or two letters are too easily found in an outdated text.
    mutating func acceptDoubtfulStart(of word: String) {
        guard let doubtfulStart, word != previousWord, !isDoubtOutdated || word.count > 2 else { return }
        learn(doubtfulStart)
    }

    private func agrees(with reported: Int) -> Bool {
        if isLost { return false }
        guard let expected, isKnown else { return true }
        guard hasLeft else { return reported == expected }
        // An app that is late for another reason could report any position, so being elsewhere proves nothing then.
        return !isWaiting && !isBetweenPlaces(reported, including: expected)
    }

    /// Whether an app that lags behind could report this position.
    private func isBetweenPlaces(_ position: Int, including current: Int) -> Bool {
        let places = trail.map(\.position)
        return position >= min(current, places.min() ?? current) && position <= max(current, places.max() ?? current)
    }

    // MARK: Moving

    /// The caret is at the end of marked text of this length.
    mutating func visitMarkedText(length: Int, now: TimeInterval) {
        if let expected { trail.append((expected + length, now)) }
    }

    /// Something was typed or written at the caret.
    mutating func advance(by length: Int, now: TimeInterval) {
        guard let position = expected, length != 0 else { return }
        trail.removeAll { now - $0.until > Self.longestDelay }
        trail.append((position, now))
        expected = position + length
    }

    /// The caret changes in a way that a slow app reports late.
    mutating func moveLate(by length: Int, now: TimeInterval) {
        guard length != 0 else { return }
        isWaiting = true
        // After leaving, `expected` is the old position, which an outdated app keeps reporting.
        if !hasLeft { advance(by: length, now: now) }
    }

    /// Marked text became real text. Chromium's caret is reported to be wrong until the page answers.
    mutating func finishMarkedText(_ word: String, now: TimeInterval) {
        advance(by: word.utf16.count, now: now)
        isWaiting = true
        doubtfulStart = nil
        require(word)
    }

    /// A character that VieTy left to the app.
    mutating func typed(_ character: Character, now: TimeInterval) {
        advance(by: String(character).utf16.count, now: now)
        if let old = requirement {
            requirement?.text = String((old.text + String(character)).suffix(old.wordLength + 2))
        }
    }

    /// The app deletes the character before the caret.
    mutating func deleteBackward(length: Int, now: TimeInterval) {
        moveLate(by: -length, now: now)
        if let old = requirement { requirement?.text = String(old.text.dropLast()) }
    }

    /// The app showed something else than it had to, or the caret moved before its position was known.
    mutating func lose() { isLost = true }

    /// Return, an arrow, a shortcut or a click. `reported` is the caret just before, if the app was asked.
    mutating func leave(from reported: Int?, now: TimeInterval, isTextCurrent: () -> Bool = { true }) {
        if let reported {
            if agrees(with: reported), isTextCurrent() { learn(reported) } else { isWaiting = true }
        } else if hasLeft {
            isWaiting = true
        }
        trail.removeAll { now - $0.until > Self.longestDelay }
        isKnown = expected != nil
        hasLeft = isKnown
        doubtfulStart = nil
        requirement = nil
    }

    /// Every app has caught up. The next report is right, unless the caret has left since.
    mutating func notePause() {
        isWaiting = false
        isKnown = false
        hasLeft = false
        isLost = false
    }

    /// The same, but there was a click, perhaps a moment ago, so the position before it still counts.
    mutating func notePauseBeforeClick() {
        isWaiting = false
        if isLost { self = CaretTracker() }
    }

    /// The same inside a word, which started at a position that stays valid or doubtful.
    mutating func notePauseInsideWord() { isWaiting = false }

    // MARK: Text

    /// A word ended and left this on the screen.
    mutating func noteWord(_ text: String) { previousWord = text }

    /// The next word must find `word`, and what is typed after it, before the caret.
    mutating func require(_ word: String) { requirement = Requirement(word: word) }

    mutating func clearRequirement() { requirement = nil }
}
