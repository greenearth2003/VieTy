import Foundation
import VietEngine
@testable import TypingCore

enum TestKey: Hashable {
    case character(Character)
    case backspace, enter, tab, left, right, down, escape
    case selectAll, copy, paste, undo, wordBackspace
    case flip, toggle

    func input(isRepeat: Bool = false, isKeypad: Bool = false) -> KeyInput {
        switch self {
        case .character(let character):
            KeyInput(keyCode: 200, characters: String(character), modifiers: isKeypad ? .numericPad : [], isRepeat: isRepeat)
        case .backspace: KeyInput(keyCode: 51, characters: "\u{7F}", isRepeat: isRepeat)
        case .enter: KeyInput(keyCode: 36, characters: "\r")
        case .tab: KeyInput(keyCode: 48, characters: "\t")
        case .left: KeyInput(keyCode: 123, characters: "\u{F702}", modifiers: .numericPad)
        case .right: KeyInput(keyCode: 124, characters: "\u{F703}", modifiers: .numericPad)
        case .down: KeyInput(keyCode: 125, characters: "\u{F701}", modifiers: .numericPad)
        case .escape: KeyInput(keyCode: 53, characters: "\u{1B}")
        case .selectAll: KeyInput(keyCode: 0, characters: "a", modifiers: .command)
        case .copy: KeyInput(keyCode: 8, characters: "c", modifiers: .command)
        case .paste: KeyInput(keyCode: 9, characters: "v", modifiers: .command)
        case .undo: KeyInput(keyCode: 6, characters: "z", modifiers: .command)
        case .wordBackspace: KeyInput(keyCode: 51, characters: "\u{7F}", modifiers: .option)
        case .flip: KeyInput(keyCode: 6, characters: "\u{1A}", modifiers: [.control, .shift])
        case .toggle: KeyInput(keyCode: 49, characters: " ", modifiers: [.control, .shift])
        }
    }
}

/// A person at the keyboard: gives each key to the session, and then to the app if the session returned it.
final class Typist {
    let environment: FakeEnvironment
    let hub: TypingHub
    let session: TypingSession
    let client: FakeTextClient
    var keyInterval: TimeInterval = 0.1
    /// How far a renumbering app moves its positions at the next key.
    var nextRenumbering: () -> Int = { 0 }
    private(set) var dispositions: [KeyDisposition] = []
    private var previousKey = TestKey.character(" ")
    private var nextWord = 1

    init(before: String = "", after: String = "", app: String? = "org.example.unknown", faults: Set<Fault> = [],
         settings: SessionSettings = SessionSettings(), hub: TypingHub? = nil) {
        let environment = hub?.environment as? FakeEnvironment ?? FakeEnvironment()
        self.environment = environment
        self.hub = hub ?? TypingHub(settings: settings, environment: environment)
        session = TypingSession(hub: self.hub)
        client = FakeTextClient(before: before, after: after, bundleID: app, faults: faults, environment: environment)
        session.activate(client: client)
    }

    @discardableResult
    func press(_ key: TestKey, isRepeat: Bool = false, isKeypad: Bool = false) -> KeyDisposition {
        environment.now += keyInterval
        client.prepareForKey(renumberedBy: nextRenumbering())
        prepareWord(for: key)
        let rangedWrites = client.rangedWrites
        let disposition = session.handle(key.input(isRepeat: isRepeat, isKeypad: isKeypad), client: client)
        if disposition == .returnedToApp { client.receive(key) }
        finishWord(after: key)
        previousKey = key
        dispositions.append(disposition)
        if client.rangedWrites > rangedWrites { deactivateBriefly() }
        return disposition
    }

    /// Types a string with the symbols of engine-spec.md section 13, and → ↓ for arrows.
    func type(_ symbols: String) {
        var isKeypad = false
        for symbol in symbols {
            switch symbol {
            case "⌫": press(.backspace)
            case "⇄": press(.flip)
            case "⎋": press(.escape)
            case "↻": press(previousKey, isRepeat: true)
            case "№": isKeypad = true; continue
            case "␣", " ": press(.character(" "))
            case "⏎": press(.enter)
            case "⇥": press(.tab)
            case "→": press(.right)
            case "←": press(.left)
            case "↓": press(.down)
            default: press(.character(symbol), isKeypad: isKeypad)
            }
            isKeypad = false
        }
    }

    func click(at position: Int) {
        environment.mouseDownCount += 1
        if client.hasMarkedText { session.commitComposition(client: client) }
        client.placeCaret(at: position)
        startNewWord()
    }

    /// Long enough for every app to have answered.
    func pause() { environment.now += 1.5 }

    private func deactivateBriefly() {
        for case .deactivatesAfterEdit(let duration) in client.faults {
            session.deactivate(client: client)
            environment.now += duration
            session.activate(client: client)
        }
    }

    // MARK: Which word a key belongs to

    private func startNewWord() {
        client.currentWord = nextWord
        nextWord += 1
        client.changeableWords = [client.currentWord]
    }

    private func prepareWord(for key: TestKey) {
        client.changeableWords = [client.currentWord]
        if key == .flip, client.document.text(ownedBy: client.currentWord).isEmpty, let previous = wordBeforeCaret {
            client.changeableWords.insert(previous)
            client.currentWord = previous
        }
    }

    /// A separator belongs to the word before it, so that the flip key may write both again.
    private func finishWord(after key: TestKey) {
        switch key {
        case .character(let character):
            if !(character.isASCII && (character.isLetter || character.isNumber)) { startNewWord() }
        case .backspace:
            if client.document.text(ownedBy: client.currentWord).isEmpty || reachesEarlierWord, let previous = wordBeforeCaret {
                client.currentWord = previous
            }
        case .flip:
            if session.openText == nil { startNewWord() }
        case .enter, .tab, .left, .right, .down, .escape, .selectAll, .copy, .paste, .undo, .wordBackspace, .toggle:
            startNewWord()
        }
    }

    private var reachesEarlierWord: Bool { wordBeforeCaret.map { $0 != client.currentWord } ?? false }

    private var wordBeforeCaret: Int? {
        let caret = client.document.selection.location
        guard caret > 0, case .word(let word) = client.document.units[caret - 1].owner else { return nil }
        return word
    }
}

extension Typist {
    /// What the app shows after typing `symbols` into a field that starts with `before`.
    static func result(of symbols: String, before: String = "", after: String = "", app: String? = "org.example.unknown",
                       faults: Set<Fault> = [], settings: SessionSettings = SessionSettings()) -> String {
        let typist = Typist(before: before, after: after, app: app, faults: faults, settings: settings)
        typist.type(symbols)
        typist.client.settle()
        return typist.client.text
    }
}
