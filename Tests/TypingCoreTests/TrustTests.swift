import Foundation
import Testing
import VietEngine
@testable import TypingCore

@Suite struct TrustTests {
    private let chrome = "com.google.Chrome"
    private func counters(_ typist: Typist) -> Diagnostics.Counters {
        typist.hub.diagnostics.counters[typist.session.app] ?? Diagnostics.Counters()
    }

    @Test(arguments: [("an", "an"), ("af", "à"), ("dd", "đ"), ("dda", "đa")])
    func onlyTheFirstWordOfAnEmptyFieldIsMarked(keys: String, text: String) {
        let typist = Typist()
        typist.type(keys)
        #expect(typist.client.hasMarkedText)
        typist.type(" ")
        #expect(typist.dispositions.dropLast().allSatisfy { $0 == .handled })
        #expect(typist.client.text == text + " ")
        typist.type("laf")
        #expect(!typist.client.hasMarkedText)
        #expect(typist.client.text == text + " là")
        #expect(counters(typist).directWords == 1)
    }

    @Test func aReadableFieldIsDirectAtOnce() {
        let typist = Typist(before: "xin ")
        typist.type("chaof")
        #expect(!typist.client.hasMarkedText)
        #expect(typist.client.text == "xin chào")
    }

    @Test func theNextChatMessageIsDirect() {
        let typist = Typist(faults: [.returnSendsMessage])
        typist.type("chaof anh nhes em⏎laf")
        #expect(typist.client.text == "là")
        #expect(!typist.client.hasMarkedText)
    }

    @Test func afterAMessageOfLessThanASecondWordsAreMarkedUntilALongerOne() {
        // The empty field looks the same as an outdated report from before the message.
        let typist = Typist(faults: [.returnSendsMessage])
        typist.type("ok⏎laf vieetj")
        #expect(typist.client.hasMarkedText)
        typist.type(" nam")
        #expect(!typist.client.hasMarkedText)
        #expect(typist.client.text == "là việt nam")
    }

    @Test func proofIsRememberedForTheApp() {
        let first = Typist(before: "xin ", app: chrome)
        first.type("chaof ")
        let second = Typist(app: chrome, hub: first.hub)
        second.type("laf")
        #expect(!second.client.hasMarkedText)
        #expect(second.client.text == "là")
    }

    @Test(arguments: [Fault.noDocumentAccess, .nilAnswers, .zeroCaretNoText, .hiddenTerminalField,
                      .takesTextAway(NSRange(location: 0, length: 1)), .takesTextAway(NSRange(location: 1, length: 0))])
    func fieldsThatCannotBeReadStayMarked(fault: Fault) {
        let typist = Typist(faults: [fault])
        typist.type("Tieengs Vieetj raats ddepj user ")
        #expect(typist.client.text == "Tiếng Việt rất đẹp user ")
        #expect(counters(typist).directWords == 0)
    }

    @Test func wrongLengthsAreNoProof() {
        let typist = Typist(before: "xin ", faults: [.wrongLengthAnswers])
        typist.type("laf laf laf laf laf laf ")
        #expect(typist.client.text == "xin là là là là là là ")
        #expect(counters(typist).directWords == 0)
        #expect(typist.session.trust.level == .refused)
        #expect(typist.session.trust.failedProofs == 4)
    }

    @Test func anAppThatIgnoresRangesShowsOneWrongWord() {
        let typist = Typist(before: "xin ", app: chrome, faults: [.ignoresRanges])
        typist.type("tieengs ")
        #expect(typist.client.text == "xin tieêngs ")
        typist.type("tieengs vieetj ")
        #expect(typist.client.text == "xin tieêngs tiếng việt ")

        let later = Typist(before: "xin ", app: chrome, hub: typist.hub)
        later.type("laf")
        #expect(later.client.hasMarkedText, "the app is not tried again while the process runs")
    }

    @Test func anInvisibleReplacementIsNoticedAtTheNextWord() {
        // Reads well, but never shows a replacement until a real key arrives.
        let typist = Typist(before: "xin ", faults: [.staleUntilPlainKey])
        typist.type("tieengs vieetj ")
        #expect(typist.client.text == "xin tiếng việt ")
        #expect(typist.client.violations.isEmpty)
    }

    @Test func twoDroppedWordsInARowEndDirectTyping() {
        let typist = Typist(before: "xin ", faults: [.renumbersPositions])
        var step = 0
        typist.nextRenumbering = { step = 1 - step; return step }
        typist.type("tieengs tieengs tieengs tieengs tieengs ")
        #expect(typist.client.text.hasSuffix("tiếng tiếng tiếng "))
        #expect(typist.client.violations.isEmpty)
    }

    @Test func visualStudioCodeStartsMarked() {
        let typist = Typist(before: "xin ", app: "com.microsoft.VSCode")
        typist.type("aa")
        #expect(typist.client.hasMarkedText)
    }

    @Test func aSelectionIsNotASuggestionEverywhere() {
        var settings = SessionSettings()
        settings.overrides["com.microsoft.VSCode"] = .withoutUnderline
        let typist = Typist(before: "xin ", app: "com.microsoft.VSCode",
                            faults: [.inlineSuggestion(["tieng"])], settings: settings)
        typist.type("tiee ")
        #expect(!typist.client.text.contains("ê"))
        #expect(typist.client.violations.isEmpty)
    }

    @Test func overridesWinOverProfilesFromTheNextWord() {
        let typist = Typist(before: "xin ", app: "com.apple.TextEdit")
        typist.type("la")
        typist.hub.settings.overrides["com.apple.TextEdit"] = .withUnderline
        typist.type("f")
        #expect(!typist.client.hasMarkedText)
        typist.type(" la")
        #expect(typist.client.hasMarkedText)
        typist.hub.settings.overrides["com.apple.TextEdit"] = .off
        typist.type("f")
        #expect(typist.client.text == "xin là là")
        let reads = typist.client.reads
        typist.type(" laf ")
        #expect(typist.client.text == "xin là là laf ")
        #expect(typist.client.reads == reads)
    }

    @Test func slowFieldsAreNotAskedAgain() {
        let typist = Typist(before: "xin ", faults: [.slow(0.15)])
        typist.type("laf ")
        let reads = typist.client.reads
        typist.type("laf vieetj ")
        #expect(typist.client.reads == reads)
        #expect(typist.client.text == "xin là là việt ")
        #expect(counters(typist).slowCalls > 0)
    }

    @Test func safariWebAppsUseTheSafariProfile() {
        let table = ProfileTable.builtIn
        #expect(table.profile(for: BundleID("com.apple.Safari.WebApp.1234")).start == .proven)
        #expect(table.profile(for: BundleID("com.apple.SafariTechnologyPreview")).start == .unknown)
        #expect(table.profile(for: nil).start == .unknown)
    }
}
