import Foundation
import Testing
import VietEngine
@testable import TypingCore

@Suite struct DirectTypingTests {
    private let textEdit = "com.apple.TextEdit"

    @Test func typesVietnameseWithoutUnderline() {
        let typist = Typist(app: textEdit)
        typist.type("Tieengs Vieetj raats ddepj ")
        #expect(typist.client.text == "Tiếng Việt rất đẹp ")
        #expect(typist.hub.diagnostics.counters[BundleID(textEdit)]?.markedWords ?? 0 == 0)
        #expect(typist.client.violations.isEmpty)
    }

    @Test func firstLetterIsARealKeyAndLaterOnesAreNot() {
        let typist = Typist(app: textEdit)
        #expect(typist.press(.character("a")) == .returnedToApp)
        #expect(typist.press(.character("n")) == .handled)
        #expect(typist.press(.character(" ")) == .returnedToApp)
        #expect(typist.client.text == "an ")
    }

    @Test(arguments: [("w", "ư"), ("W", "Ư")])
    func standaloneWIsWritten(key: String, letter: String) {
        var settings = SessionSettings()
        settings.engineOptions.standaloneW = true
        let typist = Typist(app: textEdit, settings: settings)
        #expect(typist.press(.character(Character(key))) == .handled)
        #expect(typist.client.text == letter)
        #expect(Typist.result(of: key + "a ", app: textEdit) == key + "a ")
    }

    @Test(arguments: [
        ("text⌫⌫⌫o", "to"), ("server⌫⌫⌫⌫t", "set"), ("tieesngw⌫⌫⌫⌫⌫⌫m", "tim"), ("hoafn⌫ ", "hòa "),
        ("chuws⌫ajc", "chạc"), ("a⌫as", "á"), ("as⌫as", "á"),
    ])
    func backspaceIsLeftToTheApp(keys: String, text: String) {
        let typist = Typist(before: "xin ", app: textEdit)
        typist.type(keys)
        #expect(typist.client.text == "xin " + text)
        for (symbol, disposition) in zip(keys, typist.dispositions) where symbol == "⌫" {
            #expect(disposition == .returnedToApp)
        }
    }

    @Test(arguments: [("tháy", "thasy ⌫a", "thấy"), ("bieet", "bieet ⌫s", "biết"), ("this", "this ⌫s", "thiss")])
    func backspaceReopensTheWord(word: String, keys: String, text: String) {
        #expect(Typist.result(of: keys, app: textEdit) == text)
    }

    @Test func reopenedWordIsNotTouchedIfTheAppChangedIt() {
        let typist = Typist(app: textEdit, faults: [.autocorrects(["tháy": "thầy"])])
        typist.type("thasy ⌫a ")
        #expect(typist.client.text == "thầya ")
        #expect(typist.client.violations.isEmpty)
    }

    @Test func wordsReopenOnlyOnce() {
        #expect(Typist.result(of: "thasy  ⌫⌫a", app: textEdit) == "tháya")
    }

    @Test(arguments: ["user", "data"])
    func leavingAWordRestoresEnglish(word: String) {
        for key in [TestKey.selectAll, .copy, .down, .escape, .left] {
            for app in [textEdit, "com.microsoft.Excel"] {
                let typist = Typist(before: "xin ", app: app)
                typist.type(word)
                #expect(typist.press(key) == .returnedToApp)
                #expect(typist.client.text == "xin " + word, "\(key) in \(app)")
            }
        }
    }

    @Test func undoAndWordDeletionDoNotWriteFirst() {
        for key in [TestKey.undo, .wordBackspace] {
            let typist = Typist(before: "xin ", app: textEdit)
            typist.type("user")
            let writes = typist.client.writes
            #expect(typist.press(key) == .returnedToApp)
            #expect(typist.client.writes == writes)
            #expect(typist.session.openText == nil)
        }
    }

    @Test func oneReplacementCoversTheSuggestion() {
        let typist = Typist(app: textEdit, faults: [.inlineSuggestion(["đặng.vn", "đang", "ánh"])])
        typist.type("dda")
        #expect(typist.client.text == "đang")
        typist.type("⎋")
        typist.pause()
        typist.type(" as")
        #expect(typist.client.text == "đa ánh")
        #expect(typist.client.violations.isEmpty)
    }

    @Test func arrowsKeepTheSuggestion() {
        let typist = Typist(app: textEdit, faults: [.inlineSuggestion(["ủe.vn"])])
        typist.type("user")
        #expect(typist.client.text == "ủe.vn")
        let writes = typist.client.writes
        typist.press(.right)
        #expect(typist.client.writes == writes)
        #expect(typist.client.text == "ủe.vn")
    }

    @Test func backspaceRemovesOnlyASuggestion() {
        let typist = Typist(app: textEdit, faults: [.inlineSuggestion(["tiên"])])
        typist.type("ti⌫")
        #expect(typist.client.text == "ti")
        typist.type("ms ")
        #expect(typist.client.text == "tím ")
    }

    @Test func typingOverASelectionAndInsideText() {
        let typist = Typist(before: "một hai ", after: " ba", app: textEdit)
        typist.type("dduwowcj ")
        #expect(typist.client.text == "một hai được  ba")
        typist.press(.selectAll)
        typist.type("as")
        #expect(typist.client.text == "á")
    }

    @Test func aClickEndsTheWordWithoutWriting() {
        let typist = Typist(before: "xin chao", app: textEdit)
        typist.type(" use")
        typist.click(at: 3)
        let writes = typist.client.writes
        typist.type("s")
        #expect(typist.client.writes == writes)
        #expect(typist.client.text == "xins chao úe")
        #expect(typist.client.violations.isEmpty)
    }

    @Test func caretMovedByAScriptIsNoticed() {
        let typist = Typist(before: "a a a ", app: textEdit)
        typist.type("a")
        typist.client.placeCaret(at: 1)
        typist.type("s")
        #expect(typist.client.text == "as a a a")
        #expect(typist.client.violations.isEmpty)
    }

    @Test(arguments: [("nguyeen", "x"), ("khoong", "s")])
    func aDroppedWordStaysAsTyped(start: String, rest: String) {
        let half = String(start.prefix { $0 != "e" && $0 != "o" })
        let doubled = start.dropFirst(half.count).prefix(1)
        let typist = Typist(before: "xin ", app: textEdit)
        typist.type(half + doubled)
        // The app inserts something before the word, so the word is no longer where it was.
        typist.client.insertBehindOurBack("!", at: 0)
        let writes = typist.client.writes
        typist.type(String(start.dropFirst(half.count + 1)) + rest)
        #expect(typist.client.text == "!xin " + start + rest)
        #expect(typist.client.writes == writes)
        #expect(typist.client.violations.isEmpty)
        typist.type("⌫⌫aas")
        #expect(typist.client.writes == writes, "Backspace does not end a dropped word")
        typist.type(" laf ")
        #expect(typist.client.text.hasSuffix(" là "))
    }

    @Test func flipSwapsOpenAndFinishedWords() {
        let typist = Typist(before: "xin ", app: textEdit)
        var learned: [String: Verdict] = [:]
        typist.hub.onLearn = { learned[$0] = $1 }
        typist.type("user⇄")
        #expect(typist.client.text == "xin user")
        #expect(learned.isEmpty)
        typist.type("⇄ ")
        #expect(typist.client.text == "xin ủe ")
        typist.type("Docs ⇄")
        #expect(typist.client.text == "xin ủe Docs ")
        #expect(learned == ["docs": .english])
        typist.type("docs docs⇄ ⇄")
        #expect(learned["docs"] != nil)
        #expect(typist.client.violations.isEmpty)
    }

    @Test func aLearnedWordIsUsedAtTheNextWord() {
        let typist = Typist(before: "xin ", app: textEdit)
        typist.type("tes ⇄tes ")
        #expect(typist.client.text == "xin tes tes ")
    }

    @Test(arguments: [("sha256sex ", "sha256sex "), ("utf8mas ", "utf8mas "), ("a↻↻↻ ", "aaaa "), ("ddi↻↻ ", "điii ")])
    func digitsAndHeldKeysAreTheEnginesDecision(keys: String, text: String) {
        #expect(Typist.result(of: keys, app: textEdit) == text)
    }

    @Test func keypadDigitsAreNotMarks() {
        var settings = SessionSettings()
        settings.engineOptions.method = .vni
        #expect(Typist.result(of: "ba№1 ba1 ", app: textEdit, settings: settings) == "ba1 bá ")
    }
}
