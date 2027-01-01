import Foundation
import Testing
import VietEngine
@testable import TypingCore

@Suite struct LifecycleTests {
    private let textEdit = "com.apple.TextEdit"
    private let excel = "com.microsoft.Excel"

    @Test(arguments: [0, 1, 2, 3])
    func aMarkedWordIsWrittenExactlyOnce(order: Int) {
        let typist = Typist(app: excel)
        typist.type("vieetj")
        let commit = { typist.session.commitComposition(client: typist.client) }
        let deactivate = { typist.session.deactivate(client: typist.client) }
        switch order {
        case 0: commit(); deactivate()
        case 1: deactivate(); commit()
        case 2: commit(); commit(); deactivate(); deactivate()
        default: deactivate(); deactivate(); typist.session.forgetEverything()
        }
        #expect(typist.client.text == "việt")
        #expect(!typist.client.hasMarkedText)
        typist.session.activate(client: typist.client)
        typist.type(" laf ")
        #expect(typist.client.text == "việt là ")
    }

    @Test func aDirectWordIsClosedWithoutWriting() {
        let typist = Typist(before: "xin ", app: textEdit)
        typist.type("user")
        let writes = typist.client.writes
        typist.session.commitComposition(client: typist.client)
        typist.session.deactivate(client: typist.client)
        #expect(typist.client.writes == writes)
        #expect(typist.client.text == "xin ủe")
    }

    @Test func aFieldThatBlinksKeepsItsWord() {
        for blink in [0.01, 0.02] {
            let typist = Typist(before: "xin ", app: "com.apple.Safari", faults: [.deactivatesAfterEdit(blink)])
            typist.type("tieengs vieetj ")
            #expect(typist.client.text == "xin tiếng việt ")
        }
    }

    @Test func aLongerAbsenceEndsTheWord() {
        let typist = Typist(before: "xin ", app: textEdit)
        typist.type("la")
        typist.session.deactivate(client: typist.client)
        typist.environment.now += 0.4
        typist.session.activate(client: typist.client)
        #expect(typist.session.openText == nil)
        typist.type("f")
        #expect(typist.client.text == "xin laf")
    }

    @Test func aResumedWordIsCheckedFirst() {
        let typist = Typist(before: "a a ", app: textEdit)
        typist.type("a")
        typist.session.deactivate(client: typist.client)
        typist.client.placeCaret(at: 1)
        typist.session.activate(client: typist.client)
        typist.type("s")
        #expect(typist.client.text == "as a a")
        #expect(typist.client.violations.isEmpty)
    }

    @Test func aDroppedWordStaysDroppedWhenTheFieldBlinks() {
        let typist = Typist(before: "xin ", app: textEdit)
        typist.type("nguye")
        typist.client.insertBehindOurBack("!", at: 0)
        typist.type("e")
        typist.session.deactivate(client: typist.client)
        typist.session.activate(client: typist.client)
        typist.type("nx")
        #expect(typist.client.text == "!xin nguyeenx")
    }

    @Test func theFirstKeyActivatesTheSessionIfMacOSDidNot() {
        let environment = FakeEnvironment()
        let session = TypingSession(hub: TypingHub(environment: environment))
        let client = FakeTextClient(bundleID: excel, environment: environment)
        #expect(session.handle(TestKey.character("a").input(), client: client) == .handled)
        #expect(client.hasMarkedText)
    }

    @Test func nothingTypedStaysInMemory() {
        let typist = Typist(before: "xin ", app: textEdit)
        typist.type("vieetj")
        typist.session.deactivate(client: typist.client)
        typist.session.forgetEverything()
        #expect(typist.session.engine.currentKeys.isEmpty)
        #expect(typist.session.finishedWord == nil)
    }

    /// The host forgets everything 250 ms after the field was left, which must not hide how short the absence was.
    @Test func aCaretReportedSoonAfterReturningIsNotTrusted() {
        for (absence, isMarked) in [(0.5, true), (1.5, false)] {
            let typist = Typist(before: "xin ", app: textEdit)
            typist.type("la")
            typist.session.deactivate(client: typist.client)
            typist.environment.now += TypingSession.resumeWindow
            typist.session.forgetEverything()
            typist.environment.now += absence - TypingSession.resumeWindow
            typist.session.activate(client: typist.client)
            typist.type(" a")
            #expect(typist.client.hasMarkedText == isMarked)
        }
    }

    @Test func theLanguageShortcutEndsTheWordFirst() {
        let typist = Typist(before: "xin ", app: textEdit)
        var changes: [Language] = []
        typist.hub.onLanguageChange = { language, _, _ in changes.append(language) }
        typist.type("user")
        #expect(typist.press(.toggle) == .handled)
        #expect(typist.client.text == "xin user")
        typist.type(" as ")
        #expect(typist.client.text == "xin user as ")
        typist.press(.toggle)
        typist.type("vieetj")
        #expect(typist.client.text == "xin user as việt")
        #expect(changes == [.english, .vietnamese])
    }

    @Test func theMenuCanSwitchTheLanguageInsideAWord() {
        let typist = Typist(before: "xin ", app: excel)
        typist.type("vieet")
        typist.hub.setLanguage(.english, bundleID: excel)
        typist.type("j ")
        #expect(typist.client.text == "xin vieetj ")
        #expect(!typist.client.hasMarkedText)
    }

    @Test func theLanguageIsRememberedPerAppOnlyIfAsked() {
        var settings = SessionSettings()
        settings.remembersLanguagePerApp = true
        let editor = Typist(app: textEdit, settings: settings)
        editor.press(.toggle)
        #expect(editor.hub.settings.languagePerApp == [textEdit: .english])
        let sheet = Typist(app: excel, hub: editor.hub)
        sheet.press(.toggle)
        #expect(editor.hub.settings.language == .vietnamese)
        editor.session.deactivate(client: editor.client)
        editor.pause()
        editor.session.activate(client: editor.client)
        #expect(editor.hub.settings.language == .english)
    }
}
