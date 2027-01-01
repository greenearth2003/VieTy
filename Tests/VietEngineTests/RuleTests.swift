import Testing
import VietEngine

/// Rules the vectors do not reach.
@Suite struct RuleTests {
    @Test func aHeldMarkKeyIsTakenBackEvenIfItsHornMoved() {
        // `huow` shows `huơ`: the w belongs to the pair although the u is plain.
        #expect(SimulatedScreen.result(of: "huow↻") == "huoww")
    }

    @Test func repeatWithoutTheSameKeyBeforeIsAPress() {
        var engine = Engine()
        _ = engine.handle("a")
        _ = engine.handle("s", origin: .autoRepeat)
        #expect(engine.currentText == "á")
    }

    @Test func wordStaysJoinedAfterItWasErased() {
        #expect(SimulatedScreen.result(of: "@last␣") == "@last␣")
        #expect(SimulatedScreen.result(of: "@k⌫last␣") == "@last␣")
        #expect(SimulatedScreen.result(of: "@⌫last␣") == "lát␣")
    }

    @Test func anAddressEndsAtTheNextSpace() {
        #expect(SimulatedScreen.result(of: "https://docs.com/cos␣cos␣") == "https://docs.com/cos␣có␣")
        #expect(SimulatedScreen.result(of: "https://docs␣⌫s.cos␣") == "https://docss.cos␣")
        // Deleting a separator ends the address, because the engine no longer knows what is before the caret.
        #expect(SimulatedScreen.result(of: "https://⌫⌫⌫␣cos␣") == "https␣có␣")
        #expect(SimulatedScreen.result(of: "a:␣//cos␣") == "a:␣//có␣")
    }

    @Test func thePreviousWordCountsOnlyAcrossOneSpace() {
        for (keys, text) in [("xe␣bus␣", "xe␣bus␣"), ("Xe␣Bus␣", "Xe␣Bus␣"), ("xe␣␣bus␣", "xe␣␣bú␣"), ("xe-bus␣", "xe-bú␣"),
                             ("xe␣bus␣⌫⌫⌫⌫bus␣", "xe␣bus␣")] {
            #expect(SimulatedScreen.result(of: keys) == text)
        }
        var screen = SimulatedScreen()
        screen.replay("anh␣xe␣")
        screen.engine.reset()
        screen.replay("anh␣bus␣")
        #expect(screen.text == "anh xe anh bú ")
    }

    @Test func aHornKeyForEachLetterOfThePairCanBeUndoneTogether() {
        #expect(SimulatedScreen.result(of: "nguwoiw⌫") == "ngươ")
        #expect(SimulatedScreen.result(of: "nguwoiwwi") == "nguwoiwi")
    }

    /// Everyday words that begin with w, for people who type ư with w alone.
    @Test func englishWordsWithWSurviveStandaloneW() {
        let words = "wifi web window windows with work word want watch water way week welcome well win wall wallet worst worse "
            + "wrong write wrap wait walk warning swift switch tweet two power flow follow tomorrow show low now new news view"
        for word in words.split(separator: " ") {
            for before in ["", "the␣", "anh␣"] where before != "anh␣" || !["low", "now"].contains(word) {
                let keys = before + word + "␣"
                #expect(SimulatedScreen.result(of: keys, options: EngineOptions(standaloneW: true)) == keys)
            }
        }
    }

    @Test func learnedChoicesWinOverTheLexicon() {
        var screen = SimulatedScreen()
        screen.engine.learned = ["this": .vietnamese, "cos": .english, "car": .preferEnglish]
        screen.replay("this␣Cos␣car␣")
        #expect(screen.text == "thí Cos cả ")
    }

    @Test func learnedChoicesNeedFullRestore() {
        var screen = SimulatedScreen(options: EngineOptions(restore: .illegalOnly))
        screen.engine.learned = ["cos": .english]
        screen.replay("cos␣")
        #expect(screen.text == "có ")
    }

    @Test func keysAddedToAPinnedWordAreComposedByTheNextFlip() {
        #expect(SimulatedScreen.result(of: "cos⇄n") == "cosn")
        #expect(SimulatedScreen.result(of: "cos⇄n⇄") == "cón")
        #expect(SimulatedScreen.result(of: "cos⇄n␣⇄⌫") == "cón")
    }

    @Test func aCapitalMovedByBackspaceIsNotACaseBreak() {
        #expect(SimulatedScreen.result(of: "osOTo") == "óTo")
        #expect(SimulatedScreen.result(of: "osOTo⌫") == "óT")
        #expect(SimulatedScreen.result(of: "osOTo⌫⌫") == "ó")
    }

    @Test func digitsInAPinnedWordAreNeverLost() {
        let vni = EngineOptions(method: .vni)
        #expect(SimulatedScreen.result(of: "A5u⇄9u⌫", options: vni) == "A5u9")
        #expect(SimulatedScreen.result(of: "A5u⇄9u⇄", options: vni) == "A5u9u")
        #expect(SimulatedScreen.result(of: "a1⇄№2⇄", options: vni) == "á2")
        #expect(SimulatedScreen.result(of: "a1⇄2⇄", options: vni) == "à")
        #expect(SimulatedScreen.result(of: "cas⇄9⇄") == "cas9")
    }

    @Test func mixedNumberCannotBeReopenedOrFlipped() {
        let vni = EngineOptions(method: .vni)
        #expect(SimulatedScreen.result(of: "na8m2024␣⇄", options: vni) == "năm2024␣")
        #expect(SimulatedScreen.result(of: "na8m2024␣⌫1", options: vni) == "năm20241")
        #expect(SimulatedScreen.result(of: "bai10␣⌫⌫", options: vni) == "bai1")
    }

    @Test func flipReportsTheChoice() throws {
        var screen = SimulatedScreen()
        screen.replay("this␣")
        let output = screen.engine.toggleRaw()
        let word = try #require(output.committed)
        #expect(output.key == .consume)
        #expect(output.edit == TextEdit(deleteCount: 3, insert: "í "))
        #expect((word.keys, word.text, word.composed, word.restored) == ("this", "thí", "thí", false))
        #expect(screen.engine.context == LanguageContext(last: .vietnamese))
    }

    @Test func flipWithoutADifferenceLeavesTheKeyToTheApp() {
        var engine = Engine()
        #expect(engine.toggleRaw() == EngineOutput(key: .passThrough))
        _ = engine.handle("a")
        #expect(engine.toggleRaw() == EngineOutput(key: .passThrough))
    }

    @Test func contextFollowsTheWords() {
        func context(after symbols: String) -> LanguageContext {
            var screen = SimulatedScreen()
            screen.replay(symbols)
            return screen.engine.context
        }
        #expect(context(after: "lafm␣") == LanguageContext(last: .vietnamese))
        #expect(context(after: "the␣string␣") == LanguageContext(last: .english, inEnglishPhrase: true))
        #expect(context(after: "lafm␣string␣") == LanguageContext(last: .english))
        #expect(context(after: "the␣kim␣") == LanguageContext(last: .english, inEnglishPhrase: true))
        #expect(context(after: "lafm.") == LanguageContext(last: .vietnamese))
        #expect(context(after: "the␣string!") == LanguageContext(last: .english))
        #expect(context(after: "lafm⏎") == .unknown)
        #expect(context(after: "lafm␣My␣") == LanguageContext(last: .vietnamese))
        #expect(context(after: "My␣") == LanguageContext(last: .english, inEnglishPhrase: true))
        #expect(context(after: "the␣lafm␣⌫") == LanguageContext(last: .english, inEnglishPhrase: true))
    }

    @Test func newOptionsForgetTheWord() {
        var engine = Engine()
        for key in "the cas" { _ = engine.handle(key) }
        engine.options.method = .vni
        #expect(!engine.isComposing)
        #expect(engine.context == .unknown)
        for key in "a1" { _ = engine.handle(key) }
        #expect(engine.currentText == "á")
    }

    @Test func composeRefusesBoundaries() {
        #expect(Engine.compose("a b") == nil)
        #expect(Engine.compose("a1") == nil)
        #expect(Engine.compose("é") == nil)
        #expect(Engine.compose("")?.text == "")
        #expect(Engine.compose("sha256")?.isLiteral == true)
        #expect(Engine.compose("ass")?.hasUndo == true)
    }

    @Test func lineEndsCannotBeReopened() {
        for end: Character in ["\n", "\r", "\r\n", "\t"] {
            var engine = Engine()
            for key in "cas" { _ = engine.handle(key) }
            #expect(engine.handle(end).committed?.text == "cá")
            #expect(engine.backspace() == EngineOutput(key: .passThrough))
            #expect(!engine.isComposing)
        }
    }
}
