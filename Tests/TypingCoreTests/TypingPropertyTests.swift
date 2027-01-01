import Foundation
import Testing
import VietEngine
@testable import TypingCore

@Suite struct TypingPropertyTests {
    // MARK: Correctness

    @Test(arguments: ["com.apple.TextEdit", "com.microsoft.Excel", "com.google.Chrome"])
    func anHonestAppShowsExactlyWhatTheEngineSays(app: String) {
        forEachSeed(4000) { seed in
            var keys = RandomKeys(seed: seed)
            let isMarked = app == "com.microsoft.Excel"
            let typist = Typist(before: "xin ", app: app)
            var model = ScreenModel(before: "xin ", reopensWords: !isMarked)
            var startsAfterLetter = false
            for _ in 0..<80 {
                var key = keys.next()
                if keys.generator.chance(3) { key = [.flip, .enter, .tab, .escape].randomElement(using: &keys.generator)! }
                let isRepeat = keys.generator.chance(3)
                typist.keyInterval = Double.random(in: 0.02...0.4, using: &keys.generator)
                model.learn(typist.hub.settings.learned)
                let before = typist.client.text, writes = typist.client.writes, hadWord = typist.session.openText != nil
                typist.press(key, isRepeat: isRepeat)
                model.press(key, isRepeat: isRepeat)
                if !hadWord, key != .backspace, typist.session.openText != nil {
                    startsAfterLetter = before.last.map { $0.isLetter || $0.isNumber } ?? false
                }
                if [.enter, .tab, .escape].contains(key) { typist.pause() }

                // The app performs Backspace by itself, so a tone that has to move waits for the next letter.
                let mayWait = key == .backspace || (key == .flip && typist.client.text == before)
                let isEqual = mayWait ? typist.client.text.count == model.text.count : typist.client.text == model.text
                // Once a word that started right after older letters was left, its start looks as if the text had
                // changed. VieTy then writes nothing.
                if startsAfterLetter, typist.client.writes == writes, isDropped(typist) || !isEqual { return }
                #expect(!isDropped(typist), "seed \(seed)")
                guard isEqual else {
                    Issue.record("seed \(seed): \(typist.client.text) instead of \(model.text)")
                    return
                }
                if let problem = disagreement(typist) { Issue.record("seed \(seed): \(problem)"); return }
            }
            guard let counters = typist.hub.diagnostics.counters[typist.session.app] else { return }
            #expect(isMarked ? counters.directWords == 0 : counters.markedWords == 0, "seed \(seed)")
        }
    }

    /// The word VieTy believes to be open is the text before the caret, and as long as the engine's.
    private func disagreement(_ typist: Typist) -> String? {
        guard case .direct(let word) = typist.session.state else { return nil }
        let document = typist.client.document
        let before = String(decoding: document.units[..<document.selection.location].map(\.code), as: UTF16.self)
        if word.shown.count != typist.session.engine.currentText.count { return "different lengths" }
        return before.hasSuffix(word.shown) ? nil : "\(before) does not end with \(word.shown)"
    }

    // MARK: Nothing is lost

    @Test(arguments: [
        [], [Fault.chromiumCache(0.25)], [.chromiumCache(0.9)], [.chromiumAnswersOneByOne(0.3)], [.chromiumAnswersOneByOne(0.9)],
        [.staleUntilPlainKey], [.appliesLate(3)], [.renumbersPositions], [.slow(0.03)], [.slow(0.2)], [.noDocumentAccess],
        [.zeroCaretNoText], [.hiddenTerminalField], [.nilAnswers], [.wrongLengthAnswers], [.deactivatesAfterEdit(0.02)],
    ])
    func everyKeyIsStillThere(faults: [Fault]) {
        forEachSeed(600) { seed in
            var generator = SeededGenerator(seed: seed)
            let typist = Typist(before: generator.chance(50) ? "xin " : "", faults: Set(faults))
            typist.nextRenumbering = { Int(seed % 3) }
            let before = typist.client.text
            var words: [(typed: String, possible: PossibleTexts)] = []
            for _ in 0..<12 {
                var possible = PossibleTexts(), typed = "", length = 0
                let keys = ["tieengs", "vieetj", "nguyeenx", "dduowngf", "hoafn", "user", "data", "as", "aa", "la", "office"]
                    .randomElement(using: &generator)!
                for key in keys {
                    typist.keyInterval = Double.random(in: 0.02...0.3, using: &generator)
                    typist.press(.character(key))
                    possible.type(key)
                    typed.append(key)
                    length += 1
                    // At least one letter stays, whatever the keys before became.
                    if length > 4, generator.chance(15) {
                        typist.press(.backspace)
                        possible.backspace()
                        typed.append("⌫")
                        length = 2
                    }
                }
                typist.press(.character(" "))
                words.append((typed, possible))
            }
            typist.client.settle()
            let shown = typist.client.text.dropFirst(before.count).split(separator: " ").map(String.init)
            #expect(shown.count == words.count, "seed \(seed): \(shown)")
            for (text, word) in zip(shown, words) where !word.possible.texts().contains(text) {
                Issue.record("seed \(seed): \(word.typed) became \(text)")
            }
        }
    }

    @Test(arguments: ["com.apple.TextEdit", "com.microsoft.Excel", "org.example.unknown"])
    func noOrderOfCallbacksLosesOrDoublesAWord(app: String) {
        forEachSeed(3000) { seed in
            var generator = SeededGenerator(seed: seed)
            let typist = Typist(before: "xin ", app: app)
            var expected = "xin "
            for _ in 0..<60 {
                switch Int.random(in: 0..<10, using: &generator) {
                case 0: typist.session.commitComposition(client: typist.client)
                case 1: typist.session.deactivate(client: typist.client)
                case 2: typist.session.activate(client: typist.client)
                case 3: typist.environment.now += 0.3
                default:
                    // No marks can come from these letters, so the text is known whatever ends the words.
                    let character = "bcghkmp .".randomElement(using: &generator)!
                    typist.press(.character(character))
                    expected.append(character)
                }
            }
            typist.session.deactivate(client: typist.client)
            #expect(typist.client.text == expected, "seed \(seed)")
            #expect(!typist.client.hasMarkedText, "seed \(seed)")
        }
    }

    // MARK: Staying out

    @Test func rawMeansRaw() {
        forEachSeed(1000) { seed in
            var keys = RandomKeys(seed: seed)
            var settings = SessionSettings()
            if keys.generator.chance(50) { settings.language = .english }
            let typist = Typist(before: "xin ", app: "com.apple.TextEdit", settings: settings)
            typist.environment.isSecureInputOn = settings.language == .vietnamese
            typist.environment.holder = .clientApp
            for _ in 0..<60 {
                #expect(typist.press(keys.next()) == .returnedToApp)
                #expect(typist.session.engine.currentKeys.isEmpty)
            }
            #expect(typist.client.writes == 0, "seed \(seed)")
        }
    }

    @Test func aDropIsFinal() {
        var drops = 0
        forEachSeed(3000) { seed in
            var keys = RandomKeys(seed: seed)
            let typist = Typist(before: "xin ", faults: [.chromiumAnswersOneByOne(0.4)])
            for _ in 0..<80 {
                let wasDropped = isDropped(typist), writes = typist.client.writes
                let key = keys.next()
                let disposition = typist.press(key)
                guard wasDropped else { continue }
                drops += 1
                var endsWord = false
                if case .character(let character) = key { endsWord = !character.isWordKey }
                #expect(typist.client.writes == writes && disposition == .returnedToApp, "seed \(seed)")
                #expect(isDropped(typist) != endsWord, "seed \(seed)")
            }
        }
        #expect(drops > 0)
    }

    private func isDropped(_ typist: Typist) -> Bool {
        if case .dropped = typist.session.state { return true }
        return false
    }
}
