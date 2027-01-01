import Testing
import VietEngine
@testable import TypingCore

@Suite struct MarkedTypingTests {
    private let excel = "com.microsoft.Excel"
    private let terminal = "com.apple.Terminal"

    @Test func theWholeWordIsMarkedAndWrittenOnce() {
        let typist = Typist(app: excel)
        typist.type("tieengs")
        #expect(typist.client.hasMarkedText)
        #expect(typist.dispositions.allSatisfy { $0 == .handled })
        let writes = typist.client.writes
        #expect(typist.press(.character(" ")) == .returnedToApp)
        #expect(typist.client.writes == writes + 1)
        #expect(typist.client.text == "tiếng ")
        #expect(typist.client.rangedWrites == 0)
        #expect(typist.client.reads == 0)
    }

    @Test func englishIsRestored() {
        #expect(Typist.result(of: "user data office ", app: excel) == "user data office ")
    }

    @Test func backspaceEditsTheMarkedText() {
        let typist = Typist(before: "xin ", app: excel)
        typist.type("server⌫⌫⌫⌫t⌫⌫")
        #expect(typist.client.text == "xin s")
        #expect(typist.press(.backspace) == .handled)
        #expect(typist.client.text == "xin ")
        #expect(!typist.client.hasMarkedText)
        #expect(typist.press(.backspace) == .returnedToApp)
        #expect(typist.client.text == "xin")
    }

    @Test func markedWordsDoNotReopenOrFlipAfterTheyEnded() {
        #expect(Typist.result(of: "thasy ⌫a", app: excel) == "tháya")
        let typist = Typist(app: excel)
        typist.type("docs ")
        let writes = typist.client.writes
        typist.press(.flip)
        #expect(typist.client.writes == writes)
    }

    @Test func flipSwapsTheOpenWord() {
        #expect(Typist.result(of: "user⇄⇄ ", app: excel) == "ủe ")
    }

    @Test func terminalsGetTheSpaceWithTheWord() {
        let typist = Typist(app: terminal, faults: [.swallowsKeyAfterCommit, .backspaceNotForwarded])
        typist.type("cheaf")
        #expect(typist.press(.character(" ")) == .handled)
        #expect(typist.client.text == "cheaf ")
        typist.type("laf")
        #expect(typist.press(.enter) == .returnedToApp, "Return is never consumed")
        #expect(typist.client.text.hasSuffix("là"))
    }

    @Test func undoKeepsTheMarkedWord() {
        let typist = Typist(app: excel)
        typist.type("vieetj")
        #expect(typist.press(.undo) == .returnedToApp)
        #expect(typist.client.text == "việt")
    }

    @Test func aCellGetsTheWholeWord() {
        #expect(Typist.result(of: "dduwowcj⇥", app: excel, faults: [.cellEntersEditMode]) == "được\t")
        #expect(Typist.result(of: "dduwowcj⇥", app: "com.apple.Safari", faults: [.firstKeyMustBeReal]) == "được\t")
    }
}
