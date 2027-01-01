import Foundation
import VietEngine

/// Starting, changing and ending words, whatever the mode.
extension TypingSession {
    func type(_ character: Character, origin: KeyOrigin, client: any TextClient) -> KeyDisposition {
        switch state {
        case .dropped:
            if character.isWordKey {
                caret.typed(character, now: now)
                return .returnedToApp
            }
            state = .none
            return typeWithoutWord(character, origin: origin, client: client)
        case .none:
            return typeWithoutWord(character, origin: origin, client: client)
        case .direct(let word):
            let output = engine.handle(character, origin: origin)
            if output.key == .consume { return changeDirectWord(word, typing: character, client: client) }
            finishDirectWord(word, as: output.committed?.text ?? word.shown, at: character, client: client)
            caret.typed(character, now: now)
            return .returnedToApp
        case .marked:
            let output = engine.handle(character, origin: origin)
            if output.key == .consume {
                mark(engine.currentText, client: client)
                return .handled
            }
            let joinsSpace = character == " " && profile.joinsSpace
            finishMarkedWord(as: output.committed?.text ?? "", followedBy: joinsSpace ? " " : "", client: client)
            caret.typed(character, now: now)
            return joinsSpace ? .handled : .returnedToApp
        }
    }

    private func typeWithoutWord(_ character: Character, origin: KeyOrigin, client: any TextClient) -> KeyDisposition {
        useCurrentSettings()
        finishedWord = nil
        _ = engine.handle(character, origin: origin)
        guard engine.isComposing else {
            caret.typed(character, now: now)
            return .returnedToApp
        }

        let text = engine.currentText
        let (mode, reason) = chooseMode(client: client)
        record(.modeChosen(mode, reason: reason))
        switch mode {
        case .marked:
            state = .marked
            mark(text, client: client)
            return .handled
        case .direct:
            state = .direct(DirectWord(text))
            caret.clearRequirement()
            caret.advance(by: text.utf16.count, now: now)
            // Some apps start editing only on a real key, so the first letter is one whenever possible.
            if text == String(character) { return .returnedToApp }
            timed(.insert) { client.insert(text, replacing: nil) }
            return .handled
        }
    }

    /// Assigning options resets the engine, so they wait for the next word.
    private func useCurrentSettings() {
        if engine.options != hub.settings.engineOptions { engine.options = hub.settings.engineOptions }
        engine.learned = hub.settings.learned
    }

    /// Ends the open word at Return, Tab or a key that types nothing (nil).
    func endWord(at boundary: Character?, client: any TextClient) {
        switch state {
        case .none, .dropped:
            state = .none
            _ = boundary.map { engine.handle($0) } ?? engine.commit()
        case .direct(let word):
            let output = boundary.map { engine.handle($0) } ?? engine.commit()
            finishDirectWord(word, as: output.committed?.text ?? word.shown, at: boundary, client: client)
        case .marked:
            let output = boundary.map { engine.handle($0) } ?? engine.commit()
            finishMarkedWord(as: output.committed?.text ?? "", client: client)
        }
    }

    /// For keys that undo or delete by themselves: a correction now would only be undone.
    func abandonWord(client: any TextClient) {
        if case .marked = state { commitMarkedWord(client: client) }
        forgetWord()
    }

    // MARK: Marked words

    func commitMarkedWord(client: any TextClient) {
        finishMarkedWord(as: engine.commit().committed?.text ?? "", client: client)
    }

    private func finishMarkedWord(as text: String, followedBy separator: String = "", client: any TextClient) {
        compareCaretWithMarkedText(client: client)
        state = .none
        finishedWord = nil
        timed(.insert) { client.insert(text + separator, replacing: nil) }
        caret.noteWord(markedText)
        markedText = ""
        caret.finishMarkedText(text, now: now)
    }

    /// Must run before the marked text is replaced. An app that shows exactly this word, with the caret behind it,
    /// is up to date. If its caret is anywhere else, the next word cannot rely on a position either.
    private func compareCaretWithMarkedText(client: any TextClient) {
        guard mayWriteDirectly, let expected = caret.expected, let selection = readSelection(client) else { return }
        let length = markedText.utf16.count
        if let start = caret.doubtfulStart {
            if selection == NSRange(location: start + length, length: 0),
               shows(CaretTracker.Requirement(word: markedText), before: selection.location, client: client) {
                caret.acceptDoubtfulStart(of: markedText)
            }
        } else if selection.location != expected + length {
            caret.lose()
        }
    }

    private func mark(_ text: String, client: any TextClient) {
        markedText = text
        caret.visitMarkedText(length: text.utf16.count, now: now)
        timed(.setMarked) { client.setMarked(text) }
    }

    // MARK: Backspace

    func backspace(client: any TextClient) -> KeyDisposition {
        switch state {
        case .marked:
            _ = engine.backspace()
            mark(engine.currentText, client: client)
            if !engine.isComposing {
                state = .none
                caret.finishMarkedText("", now: now)
                // The next word has no text to find before the caret, so only a known position can be checked.
                caret.loseIfUnknown()
            }
            return .handled
        case .direct(let word):
            guard let selection = readSelection(client) else {
                changeTrust(.noCaret) { $0.refuse() }
                dropWord(.noCaret)
                return .returnedToApp
            }
            // The app deletes only a selected suggestion.
            if selection.length > 0 { return .returnedToApp }
            if let expected = caret.expected, !word.hasView(ofLength: word.length + selection.location - expected) {
                caret.lose()
                dropWord(.dropped)
            } else {
                deleteLast(of: word)
            }
        case .none, .dropped:
            backspaceWithoutWord(client: client)
        }
        return .returnedToApp
    }

    private func deleteLast(of word: DirectWord) {
        var word = word
        _ = engine.backspace()
        caret.deleteBackward(length: word.deleteLast(), now: now)
        trust.replacementCheck.deleteLast()
        if engine.currentText.utf16.count != word.length {
            dropWord(.dropped)
        } else if engine.isComposing {
            state = .direct(word)
        } else {
            state = .none
            trust.replacementCheck.giveUp()
        }
    }

    private func backspaceWithoutWord(client: any TextClient) {
        guard mayWriteDirectly, let selection = readSelection(client) else {
            // In a dropped word this changes nothing: the engine is empty and stays out of it.
            _ = engine.commit()
            finishedWord = nil
            caret = CaretTracker()
            return
        }
        let position = caret.expected ?? selection.location
        // The app deletes the selection and nothing before it.
        if selection.length > 0 { return }
        if case .none = state, let word = finishedWord,
           word.hasView(ofLength: word.length + selection.location - position) {
            finishedWord = nil
            _ = engine.backspace()
            if engine.isComposing {
                caret.clearRequirement()
                reopen(word)
                return
            }
        } else {
            _ = engine.commit()
            finishedWord = nil
        }
        if position > 0 { caret.deleteBackward(length: 1, now: now) }
    }

    private func reopen(_ word: DirectWord) {
        var word = word
        caret.deleteBackward(length: word.deleteLast(), now: now)
        trust.replacementCheck.deleteLast()
        word.check = .withWordStart
        state = .direct(word)
        if engine.currentText != word.shown { dropWord(.dropped) }
    }

    // MARK: Flip

    func flip(client: any TextClient) {
        switch state {
        case .marked:
            guard engine.toggleRaw().key == .consume else { return }
            mark(engine.currentText, client: client)
        case .direct(let word):
            guard engine.toggleRaw().key == .consume else { return }
            _ = writeDirectWord(word, as: engine.currentText, client: client)
        case .none:
            flipFinishedWord(client: client)
        case .dropped: break
        }
    }

    private func flipFinishedWord(client: any TextClient) {
        guard let word = finishedWord, let separator = word.shown.last,
              let choice = engine.toggleRaw().committed else { return }
        guard let changed = replaceChecked(word, with: choice.text + String(separator), client: client) else {
            forgetWord()
            return
        }
        finishedWord = changed
        if trust.replacementCheck.isWaiting { caret.require(changed.shown) }
        hub.learn(keys: choice.keys, isEnglish: choice.restored)
    }
}
