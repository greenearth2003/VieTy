import Foundation
import VietEngine

/// Words written without marked text: read before write, and measure from the caret.
extension TypingSession {
    // MARK: Changing and ending

    func changeDirectWord(_ word: DirectWord, typing character: Character, client: any TextClient) -> KeyDisposition {
        if writeDirectWord(word, as: engine.currentText, client: client) { return .handled }
        caret.typed(character, now: now)
        return .returnedToApp
    }

    /// Returns false if the word had to be dropped.
    func writeDirectWord(_ word: DirectWord, as text: String, client: any TextClient) -> Bool {
        let onlyAdds = text.hasPrefix(word.shown)
        if onlyAdds, word.check == .ifChanged, !trust.replacementCheck.isWaiting {
            var word = word
            insertAtCaret(String(text.dropFirst(word.shown.count)), after: &word, client: client)
            state = .direct(word)
            return true
        }
        guard let changed = replaceChecked(word, with: text, client: client) else {
            dropWord(nil)
            return false
        }
        state = .direct(changed)
        return true
    }

    /// The app types the boundary itself afterwards. nil ends the word without a character.
    func finishDirectWord(_ word: DirectWord, as text: String, at boundary: Character?, client: any TextClient) {
        state = .none
        finishedWord = nil
        var finished = word
        caret.noteWord(text)
        if text != word.shown || word.check == .afterPause || (boundary != nil && trust.replacementCheck.isWaiting) {
            // An arrow or Escape may accept or dismiss a suggestion, which must survive until then.
            guard let changed = replaceChecked(word, with: text, keepsSuggestion: boundary == nil, client: client) else {
                engine.reset()
                return
            }
            finished = changed
        }
        guard let boundary else { return }
        if trust.replacementCheck.isWaiting { caret.require(finished.shown) }

        let length = finished.shown.count
        finished.append(String(boundary))
        trust.replacementCheck.append(String(boundary))
        finished.check = .withWordStart
        // A combining character would join the last letter, and Backspace would take both.
        if finished.shown.count == length + 1 { finishedWord = finished }
    }

    func dropWord(_ outcome: ReplacementOutcome?) {
        engine.reset()
        state = .dropped
        finishedWord = nil
        trust.replacementCheck.giveUp()
        if let outcome { record(.replacement(outcome, microseconds: 0)) }
    }

    // MARK: Read before write

    /// Writes only if the app shows the word where it must be. nil means that nothing was written.
    func replaceChecked(_ word: DirectWord, with text: String, keepsSuggestion: Bool = false,
                        client: any TextClient) -> DirectWord? {
        let start = now
        var outcome = ReplacementOutcome.dropped
        defer { record(.replacement(outcome, microseconds: Int((now - start) * 1_000_000))) }

        guard let selection = readSelection(client) else {
            outcome = .noCaret
            changeTrust(.noCaret) { $0.refuse() }
            return nil
        }
        guard let match = match(word, at: selection, client: client), accept(match) else {
            noteFailedCheck(of: word, at: selection, client: client)
            caret.lose()
            return nil
        }
        outcome = match == .current ? .matched : .stale

        var word = word
        word.check = .ifChanged
        if text == word.shown || (keepsSuggestion && selection.length > 0) { return word }
        let change = TextChange(from: word.shown, to: text)
        if change.deletedLength == 0 {
            insertAtCaret(change.inserted, after: &word, client: client)
        } else {
            replaceEnd(of: &word, with: text, change, suggestionLength: selection.length, client: client)
        }
        return word
    }

    /// Compares the app's text with the word. Its caret must be where our own count says, allowing only for the
    /// length of an outdated text. Otherwise a short word could match some other text by chance.
    private func match(_ word: DirectWord, at selection: NSRange, client: any TextClient) -> DirectWord.Match? {
        guard let expected = caret.expected else { return nil }
        let length = word.length + selection.location - expected
        guard word.hasView(ofLength: length) else { return nil }
        if selection.length > 0, selection.location != expected || !profile.coversSuggestion { return nil }

        if word.check == .withWordStart, length < selection.location {
            guard let text = readText(client, endingAt: selection.location, length: length + 1),
                  let first = text.first, !first.isLetter, !first.isNumber else { return nil }
            return word.match(String(decoding: Array(text.utf16.dropFirst()), as: UTF16.self))
        }
        guard let text = readText(client, endingAt: selection.location, length: length),
              let match = word.match(text) else { return nil }
        // An outdated text cannot be combined with a suggestion.
        return selection.length > 0 && match == .older ? nil : match
    }

    private func accept(_ match: DirectWord.Match) -> Bool {
        if match == .current {
            trust.countMatch()
            if trust.replacementCheck.isWaiting { trust.replacementCheck = .passed }
        } else if case .waiting(let since, _) = trust.replacementCheck, now - since > CaretTracker.longestDelay {
            refuseApp()
            return false
        }
        return true
    }

    private func noteFailedCheck(of word: DirectWord, at selection: NSRange, client: any TextClient) {
        if case .waiting(_, let ignored) = trust.replacementCheck {
            let text = String(ignored.suffix(word.shown.count + 2))
            if let found = readText(client, endingAt: selection.location, length: text.utf16.count),
               TextComparison.isSame(found, text) {
                refuseApp()
                return
            }
        }
        changeTrust(.failedCheck) { $0.countFailedCheck() }
    }

    /// The app reads well but does not replace what it is told to.
    private func refuseApp() {
        hub.refuse(app)
        trust.replacementCheck = .notYetReplaced
        changeTrust(.ignoredReplacement) { $0.refuse() }
    }

    private func insertAtCaret(_ text: String, after word: inout DirectWord, client: any TextClient) {
        guard !text.isEmpty else { return }
        timed(.insert) { client.insert(text, replacing: nil) }
        word.append(text)
        caret.advance(by: text.utf16.count, now: now)
        trust.replacementCheck.append(text)
    }

    private func replaceEnd(of word: inout DirectWord, with text: String, _ change: TextChange, suggestionLength: Int,
                            client: any TextClient) {
        guard let expected = caret.expected, change.deletedLength <= expected else { return }
        let range = NSRange(location: expected - change.deletedLength, length: change.deletedLength + suggestionLength)
        timed(.insert) { client.insert(change.inserted, replacing: range) }
        if case .notYetReplaced = trust.replacementCheck {
            trust.replacementCheck = .waiting(since: now, ifIgnored: word.shown + change.inserted)
        }
        word.replace(with: text)
        caret.moveLate(by: change.inserted.utf16.count - change.deletedLength, now: now)
    }

    // MARK: Choosing the mode

    /// False if every word is marked anyway, so that the caret does not matter.
    var mayWriteDirectly: Bool {
        if trust.level == .refused || app.map(hub.refusedApps.contains) == true { return false }
        switch userChoice {
        case .withoutUnderline: return true
        case .withUnderline, .off: return false
        case nil: return profile.start != .marked
        }
    }

    /// Called once per word, before its first letter is on screen.
    func chooseMode(client: any TextClient) -> (WordMode, ModeReason) {
        let isForced = userChoice == .withoutUnderline
        if userChoice == .withUnderline { return markedWithoutReading(.userChoice) }
        if !isForced, profile.start == .marked { return markedWithoutReading(.appProfile) }
        if app.map(hub.refusedApps.contains) == true { changeTrust(.ignoredReplacement) { $0.refuse() } }
        if trust.level == .refused { return markedWithoutReading(.refusedField) }

        let isKnown = isForced || profile.start == .proven
        if trust.level == .unknown, !isKnown,
           !timed(.documentAccess, { client.supportsDocumentAccess }) {
            changeTrust(.noDocumentAccess) { $0.refuse() }
            return markedWithoutReading(.refusedField)
        }
        guard let selection = readSelection(client) else {
            changeTrust(.noCaret) { $0.refuse() }
            return markedWithoutReading(.refusedField)
        }

        let isSettled = isCaretSettled(at: selection, client: client)
        let doubt = prove(at: selection, isForced: isForced, client: client)
        // A slow answer to one of these questions refuses the field.
        if trust.level == .refused { return (.marked, .refusedField) }
        if let doubt { return (.marked, doubt) }
        if !isSettled { return (.marked, .caretNotSettled) }
        return (.direct, isForced ? .userChoice : .provenField)
    }

    private func markedWithoutReading(_ reason: ModeReason) -> (WordMode, ModeReason) {
        caret = CaretTracker()
        return (.marked, reason)
    }

    /// After a marked word, or a first replacement nobody has seen yet, the text shows whether the app is up to date.
    private func isCaretSettled(at selection: NSRange, client: any TextClient) -> Bool {
        let requirement = caret.requirement
        var isTextCurrent: Bool?
        let isSettled = caret.settle(at: selection.location) {
            let answer = requirement.map { shows($0, before: selection.location, client: client) } ?? true
            isTextCurrent = answer
            return answer
        }
        caret.clearRequirement()
        if trust.replacementCheck.isWaiting, requirement != nil {
            trust.replacementCheck = isSettled ? .passed : .notYetReplaced
            if isTextCurrent == false { changeTrust(.failedCheck) { $0.countFailedCheck() } }
        }
        return isSettled
    }

    func shows(_ required: CaretTracker.Requirement, before end: Int, client: any TextClient) -> Bool {
        let length = required.text.utf16.count
        guard length > 0 else { return true }
        let extra = required.startsWithWord && length < end ? 1 : 0
        guard let text = readText(client, endingAt: end, length: length + extra) else { return false }
        if extra == 1, let first = text.first, first.isLetter || first.isNumber { return false }
        return TextComparison.isSame(String(decoding: Array(text.utf16.dropFirst(extra)), as: UTF16.self), required.text)
    }

    /// Returns why the field may not be written to directly yet, or nil.
    private func prove(at selection: NSRange, isForced: Bool, client: any TextClient) -> ModeReason? {
        if trust.level == .refused { return .refusedField }
        if isForced || profile.start == .proven, trust.canUseMemory {
            changeTrust(isForced ? .userChoice : .appProfile) { $0.prove() }
            return nil
        }
        let before = selection.location > 0 ? readText(client, endingAt: selection.location, length: 1) : nil
        var isPlausible = true
        changeTrust(.placeholderAnswer) { isPlausible = $0.acceptsSelection(selection, characterBefore: before) }
        guard isPlausible else { return .placeholderAnswer }

        if profile.provesEveryWord {
            if selection.location == 0 { return .caretAtStart }
        } else if trust.level == .proven {
            return nil
        } else if trust.canUseMemory, let app, hub.provenApps.contains(app) {
            changeTrust(.rememberedApp) { $0.prove() }
            return nil
        }
        if selection.location == 0 { return .caretAtStart }
        guard before != nil else {
            changeTrust(.unreadableText) { $0.countFailedProof() }
            return .unreadableText
        }
        changeTrust(.readText) { $0.prove() }
        if !profile.provesEveryWord { hub.rememberProof(of: app) }
        return nil
    }
}
