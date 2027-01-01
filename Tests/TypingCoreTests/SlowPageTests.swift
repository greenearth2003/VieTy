import Foundation
import Testing
@testable import TypingCore

/// Chromium shows insertions at the caret at once, and everything else when the page has answered.
@Suite struct SlowPageTests {
    private func typist(_ before: String, delay: TimeInterval = 0.5) -> Typist {
        Typist(before: before, app: "com.google.Chrome", faults: [.chromiumCache(delay)])
    }

    @Test(arguments: [
        ("tieensg ", "tiếng "), ("tieeng⌫s ", "tiến "), ("hoafn⌫ ", "hòa "), ("a⌫af ", "à "), ("user laf ", "user là "),
        ("text laf thees ", "text là thế "), ("thasy ⌫a ", "thấy "),
    ])
    func accentsAreWrittenAtTheRightPlace(keys: String, text: String) {
        let typist = typist("xin ")
        typist.type(keys)
        typist.client.settle()
        #expect(typist.client.text == "xin " + text)
        #expect(typist.client.violations.isEmpty)
    }

    @Test func aWordAfterAnOutdatedCaretIsMarked() {
        let typist = typist("an an ")
        typist.type("la⌫⌫")
        typist.type("a")
        #expect(typist.client.hasMarkedText)
        typist.type("s ")
        #expect(typist.client.violations.isEmpty)
        #expect(typist.client.text.hasPrefix("an an "))
    }

    @Test func returnInASlowPageDoesNotHitTheLineBefore() {
        let typist = typist("la ")
        typist.type("an⏎af ")
        typist.client.settle()
        #expect(typist.client.text == "la an\nà ")
        #expect(typist.client.violations.isEmpty)
    }

    @Test func afterAPauseWordsAreDirectAgain() {
        let typist = typist("xin ")
        typist.type("la⌫⌫")
        typist.pause()
        typist.type("laf")
        #expect(!typist.client.hasMarkedText)
        #expect(typist.client.text == "xin là")
    }

    /// English keys move the caret without VieTy counting them, so a report right after them may be outdated.
    @Test func theFirstWordAfterTogglingBackIsNotWrittenAtAnOutdatedCaret() {
        for (delay, interval) in [(0.3, 0.05), (0.3, 0.1), (0.5, 0.05), (0.5, 0.1), (0.5, 0.15), (0.9, 0.2)] {
            let typist = Typist(before: "la an a ", app: "com.google.Chrome", faults: [.chromiumAnswersOneByOne(delay)])
            typist.keyInterval = interval
            typist.type("o ")
            typist.press(.toggle)
            typist.type("o")
            typist.press(.toggle)
            typist.type("oj")
            typist.client.settle()
            #expect(typist.client.violations.isEmpty, "\(delay), \(interval)")
            #expect(typist.client.text == "la an a o oọ", "\(delay), \(interval)")
        }
    }

    @Test func aPauseAfterTogglingBackIsEnoughForADirectWord() {
        let typist = typist("xin ")
        typist.press(.toggle)
        typist.type("ok ")
        typist.press(.toggle)
        typist.pause()
        typist.type("laf")
        #expect(!typist.client.hasMarkedText)
        #expect(typist.client.text == "xin ok là")
    }

    // MARK: Each of these fails if one guard against an outdated caret is removed

    private func fastTypist(_ before: String, app: String = "com.google.Chrome", fault: Fault) -> Typist {
        let typist = Typist(before: before, app: app, faults: [fault])
        typist.keyInterval = 0.05
        return typist
    }

    private func expectNoDamage(_ typist: Typist, _ text: String) {
        typist.client.settle()
        #expect(typist.client.violations.isEmpty)
        #expect(typist.client.text == text)
    }

    /// `compareCaretWithMarkedText`: the page puts text before the first word while it is being typed.
    @Test func aMarkedWordThatEndsElsewhereMakesTheCaretUnknown() {
        let typist = fastTypist("", app: "org.example.unknown", fault: .chromiumCache(0.9))
        typist.client.insertBehindOurBack("la ", at: 0)
        typist.type("a dd")
        expectNoDamage(typist, "la a đ")
    }

    /// `loseIfUnknown`: nobody knows how much a paste inserts.
    @Test func aPasteBeforeTheFirstWordMakesTheCaretUnknown() {
        let typist = fastTypist("a a ", fault: .chromiumAnswersOneByOne(0.9))
        typist.press(.paste)
        typist.type("oo")
        expectNoDamage(typist, "a a dán asô")
    }

    /// `notePauseBeforeClick`: the pause was long enough, but the click after it was a moment ago.
    @Test func aPauseDoesNotSettleAClickThatFollowsIt() {
        let typist = fastTypist("la an la ", fault: .chromiumAnswersOneByOne(0.5))
        typist.type("u")
        typist.pause()
        typist.click(at: 5)
        typist.type("n")
        typist.pause()
        typist.click(at: 2)
        typist.type("dd")
        expectNoDamage(typist, "lađ ann la u")
    }

    @Test func aPauseBeforeAClickEndsTheDistrust() {
        let typist = typist("xin chao ")
        typist.press(.copy)
        typist.pause()
        typist.click(at: 4)
        typist.environment.now += 0.6
        typist.type("af")
        #expect(!typist.client.hasMarkedText)
        expectNoDamage(typist, "xin àchao ")
    }

    /// `leavePlace` in `commitComposition`: the app ended the word and moved the caret, without a click.
    @Test func aWordEndedByTheAppLeavesItsPlace() {
        let typist = fastTypist("a a ", fault: .chromiumCache(0.5))
        typist.type(" ")
        typist.session.commitComposition(client: typist.client)
        typist.client.placeCaret(at: 0)
        typist.type("dd")
        expectNoDamage(typist, "đa a  ")
    }

    /// Nothing before the caret can show whether the app is up to date after such a word.
    @Test func anUnderlinedWordThatIsDeletedDoesNotConfirmTheCaret() {
        let typist = Typist(before: "la an la ", app: "org.example.unknown", faults: [.chromiumCache(0.9)])
        typist.keyInterval = 0.15
        typist.type("oon ")
        typist.client.placeCaret(at: 4)
        typist.pause()
        typist.type("las ti⌫⌫ee")
        expectNoDamage(typist, "la alá ên la ôn ")
    }

    @Test func anAutocorrectedWordUnderlinesOnlyForAMoment() {
        let typist = Typist(before: "xin ", faults: [.autocorrects(["thooi": "thôi", "khong": "không được"])])
        typist.type("khong ")
        typist.type("laf ")
        #expect(typist.client.text == "xin không được là ")
        typist.type("nhuwng maf thoi cungx dduwowcj ")
        typist.type("roofi")
        #expect(!typist.client.hasMarkedText)
        #expect(typist.client.text.hasSuffix("nhưng mà thoi cũng được rồi"))
    }
}
