import AppKit
import InputMethodKit
import Testing
@testable import TypingCore
@testable import VieTy

@MainActor @Suite struct ControllerTests {
    private let excel = "com.microsoft.Excel"

    @Test func aProvenAppGetsPlainText() {
        let typist = Typist(text: "xin ")
        typist.activate()
        typist.type("tieengs Vieetj vaf test file ")
        #expect(typist.field.text == "xin tiếng Việt và test file ")
        #expect(typist.field.lastMarked == nil)
    }

    @Test func aMarkedWordIsUnderlinedAndWrittenOnce() {
        let typist = Typist(app: excel)
        typist.activate()
        typist.type("vieetj")
        #expect(typist.field.lastMarked?.string == "việt")
        #expect(typist.field.lastMarked?.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int == 1)
        typist.controller.commitComposition(typist.field)
        #expect(typist.field.insertions == ["việt"])
        typist.deactivate()
        #expect(typist.field.text == "việt")
        #expect(typist.field.insertions == ["việt"])
    }

    @Test func backspaceReachesTheApp() {
        let typist = Typist(text: "xin ")
        typist.type("tieesngw\u{7F}\u{7F}\u{7F}\u{7F}\u{7F}\u{7F}m ")
        #expect(typist.field.text == "xin tim ")
    }

    @Test func keysWorkBeforeMacOSAnnouncesTheField() {
        let typist = Typist(text: "xin ")
        typist.type("vieetj ")
        #expect(typist.field.text == "xin việt ")
        #expect(typist.host.activeController === typist.controller)
    }

    @Test func oddCallsAreLeftToTheApp() {
        let typist = Typist()
        #expect(!typist.controller.handle(nil, client: typist.field))
        let keyUp = NSEvent.keyEvent(with: .keyUp, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                     context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)
        #expect(!typist.controller.handle(keyUp, client: typist.field))
        let keyDown = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                       context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)
        let orphan = VieTyInputController(server: nil, delegate: nil, client: nil)!
        #expect(!orphan.handle(keyDown, client: nil))
        orphan.activateServer(nil)
        orphan.commitComposition(nil)
        orphan.deactivateServer(nil)
        orphan.inputControllerWillClose()
    }

    @Test func aFieldThatBlinksKeepsItsWord() {
        let typist = Typist(text: "xin ")
        typist.activate()
        typist.type("vie")
        typist.deactivate()
        typist.activate()
        typist.type("etj ")
        #expect(typist.field.text == "xin việt ")
    }

    @Test func typedTextIsForgottenSoonAfterTheFieldIsLeft() async throws {
        let typist = Typist(text: "xin ")
        typist.activate()
        typist.type("vieet")
        typist.deactivate()
        let session = try session(of: typist)
        #expect(!session.engine.currentKeys.isEmpty)
        try await settle(400)
        #expect(session.engine.currentKeys.isEmpty)
        #expect(typist.field.text == "xin viêt")
    }

    private func session(of typist: Typist) throws -> TypingSession {
        try #require(Mirror(reflecting: typist.controller).superclassMirror?.descendant("session") as? TypingSession)
    }

    @Test func aClosedControllerKeepsNoText() throws {
        let typist = Typist(text: "xin ")
        typist.activate()
        typist.type("vieet")
        let session = try session(of: typist)
        #expect(!session.engine.currentKeys.isEmpty)
        typist.controller.inputControllerWillClose()
        #expect(session.engine.currentKeys.isEmpty)
        #expect(typist.field.text == "xin viêt")
    }

    @Test func aFieldWithoutDocumentAccessGetsUnderlinedText() {
        let typist = Typist(app: "org.example.unknown", text: "xin ")
        typist.field.supportsDocumentAccess = false
        typist.activate()
        typist.type("vieetj")
        #expect(typist.field.lastMarked?.string == "việt")
        typist.type(" ")
        #expect(typist.field.text == "xin việt ")
        #expect(typist.host.hub.diagnostics.counters.values.map(\.directWords) == [0])
    }

    @Test func sleepWritesAnUnderlinedWord() {
        let typist = Typist(app: excel)
        typist.activate()
        typist.type("vieetj")
        typist.host.forgetTypedText()
        #expect(typist.field.text == "việt")
        #expect(typist.field.marked.location == NSNotFound)
        typist.type(" nam")
        #expect(typist.field.text == "việt nam")
    }

    @Test func aKeyKeepsItsMeaning() {
        let keypad = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.numericPad, .capsLock], timestamp: 0,
                                      windowNumber: 0, context: nil, characters: "1", charactersIgnoringModifiers: "1",
                                      isARepeat: true, keyCode: 83)!
        let key = KeyInput(keypad)
        #expect(key.keyCode == 83)
        #expect(key.characters == "1")
        #expect(key.isRepeat)
        #expect(key.modifiers.contains(.numericPad))
        #expect(key.modifiers.isDisjoint(with: [.control, .option, .shift, .command]))
        #expect(Typist().controller.recognizedEvents(nil) == Int(NSEvent.EventTypeMask.keyDown.rawValue))
    }
}
