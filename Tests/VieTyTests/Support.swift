import AppKit
import InputMethodKit
import TypingCore
import VieTyShared
@testable import VieTy

/// A text field as IMK presents it: an Objective-C object.
final class FakeField: NSObject, IMKTextInput {
    let app: String
    var supportsDocumentAccess = true
    private(set) var text = NSMutableString()
    private(set) var marked = NSRange(location: NSNotFound, length: 0)
    private(set) var lastMarked: NSAttributedString?
    private(set) var insertions: [String] = []
    private var caret = NSRange(location: 0, length: 0)

    init(app: String, text: String = "") {
        self.app = app
        self.text.setString(text)
        caret.location = self.text.length
    }

    /// A key that the input method returned.
    func receive(_ characters: String) {
        if characters == "\u{7F}" {
            guard caret.location > 0 else { return }
            replace(NSRange(location: caret.location - 1, length: 1), with: "")
        } else {
            replace(caret, with: characters)
        }
    }

    private func replace(_ range: NSRange, with new: String) {
        text.replaceCharacters(in: range, with: new)
        caret = NSRange(location: range.location + (new as NSString).length, length: 0)
    }

    private func target(_ range: NSRange) -> NSRange {
        range.location != NSNotFound ? range : marked.location != NSNotFound ? marked : caret
    }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        let new = string as? String ?? ""
        insertions.append(new)
        replace(target(replacementRange), with: new)
        marked = NSRange(location: NSNotFound, length: 0)
    }

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        let new = string as! NSAttributedString
        let range = target(replacementRange)
        replace(range, with: new.string)
        lastMarked = new
        marked = new.length == 0 ? NSRange(location: NSNotFound, length: 0) : NSRange(location: range.location, length: new.length)
    }

    func selectedRange() -> NSRange { caret }
    func markedRange() -> NSRange { marked }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        NSMaxRange(range) <= text.length ? NSAttributedString(string: text.substring(with: range)) : nil
    }
    func length() -> Int { text.length }
    func bundleIdentifier() -> String! { app }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool {
        supportsDocumentAccess && property == TSMDocumentPropertyTag(kTSMDocumentSupportDocumentAccessPropertyTag)
    }
    func supportsUnicode() -> Bool { true }
    func validAttributesForMarkedText() -> [Any]! { [] }
    func uniqueClientIdentifierString() -> String! { "fake" }
    func windowLevel() -> CGWindowLevel { 0 }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { .zero }
    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! { [:] }
    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                        inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
}

final class FakeEnvironment: TypingEnvironment {
    var now: TimeInterval = 1000
    var mouseDownCount: UInt64 = 0
    var isSecureInputOn = false
    func secureInputHolder(forClient bundleID: String?) -> SecureInputHolder { .unknown }
}

/// The preferences domain and the notification between the two processes.
final class SharedPreferences: SettingsStorage {
    final class Channel: SettingsChangeChannel {
        var onChange: (() -> Void)?
        unowned let preferences: SharedPreferences
        init(_ preferences: SharedPreferences) { self.preferences = preferences }
        func post() { preferences.channels.forEach { $0.onChange?() } }
    }

    private var values: [String: Any] = [:]
    private var channels: [Channel] = []

    func read() -> [String: Any] { values }
    func write(_ new: [String: Any], removing removed: [String]) {
        values.merge(new) { $1 }
        for key in removed { values[key] = nil }
    }
    func makeStore() -> SettingsStore {
        let channel = Channel(self)
        channels.append(channel)
        return SettingsStore(storage: self, channel: channel)
    }
}

/// IMK accepts only its own client class when a controller is made, so the field is put in afterwards.
final class ConnectedController: VieTyInputController {
    var field: FakeField?
    override func client() -> (any IMKTextInput & NSObjectProtocol)! { field }
}

/// Stands in for the system log.
final class LogRecorder {
    struct Line: Equatable { let app: String?, entry: DiagnosticLog.Entry }
    var lines: [Line] = []
}

/// One text field with its controller, as macOS would connect them.
final class Typist {
    let environment: FakeEnvironment
    let preferences: SharedPreferences
    let log: LogRecorder
    let host: InputHost
    let field: FakeField
    let controller: ConnectedController

    init(app: String = "com.apple.TextEdit", text: String = "", sharing other: Typist? = nil) {
        environment = other?.environment ?? FakeEnvironment()
        preferences = other?.preferences ?? SharedPreferences()
        let log = other?.log ?? LogRecorder()
        self.log = log
        host = other?.host ?? InputHost(store: preferences.makeStore(), environment: environment,
                                        writeLog: { log.lines.append(.init(app: $1?.rawValue, entry: $0)) })
        InputHost.current = host
        field = FakeField(app: app, text: text)
        controller = ConnectedController(server: nil, delegate: nil, client: nil)
        controller.field = field
    }

    func activate() { controller.activateServer(field) }
    func deactivate() { controller.deactivateServer(field) }

    @discardableResult
    func press(_ characters: String, code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) -> Bool {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)
        environment.now += 0.1
        let isHandled = controller.handle(event, client: field)
        if !isHandled, flags.isDisjoint(with: [.command, .control]) { field.receive(characters) }
        return isHandled
    }

    func type(_ text: String) {
        for character in text { press(String(character), code: character == "\u{7F}" ? 51 : 0) }
    }

    func toggle() -> Bool { press(" ", code: 49, [.control, .shift]) }
    func flip() -> Bool { press("\u{1A}", code: 6, [.control, .shift]) }
}

/// Lets work run that was put on the main queue.
func settle(_ milliseconds: Int = 20) async throws { try await Task.sleep(for: .milliseconds(milliseconds)) }
