import AppKit
import Testing
import VietEngine
@testable import VieTySettings
import VieTyShared

@MainActor @Suite struct PracticeTests {
    private let view = PracticeTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 60))

    init() { configure(EngineOptions()) }

    private func configure(_ options: EngineOptions, learned: [String: Verdict] = [:]) {
        view.configure(options: options, learned: learned, flipShortcut: .defaultFlip)
    }

    /// `<` is Backspace, `~` is the flip shortcut.
    private func type(_ keys: String) {
        for key in keys {
            switch key {
            case "<": view.keyDown(with: keyEvent("\u{7F}", code: 51))
            case "~": view.keyDown(with: keyEvent("\u{1A}", code: 6, [.control, .shift]))
            case "\n": view.keyDown(with: keyEvent("\r", code: 36))
            default: view.keyDown(with: keyEvent(String(key)))
            }
        }
    }

    @Test(arguments: [
        ("Tieengs Vieetj raats ddepj.", "Tiếng Việt rất đẹp."),
        ("user data windows ", "user data windows "),
        ("hoaf\nthuys ", "hòa\nthúy "),
        ("text<<<o ", "to "),
        ("bieet <s ", "biết "),
        ("vieets~", "vieets"),
        ("a<<<", ""),
    ])
    func typesAsTheEngineDoes(keys: String, expected: String) {
        type(keys)
        #expect(view.string == expected)
    }

    @Test func followsTheSettings() {
        configure(EngineOptions(method: .vni, toneStyle: .modern))
        type("hoa2 ")
        configure(EngineOptions(method: .telex), learned: ["as": .english])
        type("as af ")
        #expect(view.string == "hoà as à ")
    }

    @Test func aMovedCaretStartsANewWord() {
        type("toi an")
        view.setSelectedRange(NSRange(location: 1, length: 0))
        type("s")
        #expect(view.string == "tsoi an")
        view.setSelectedRange(NSRange(location: 1, length: 6))
        type("aa")
        #expect(view.string == "tâ")
    }

    @Test func changedTextIsNeverRewritten() {
        type("vie")
        view.string = "abc"
        view.setSelectedRange(NSRange(location: 3, length: 0))
        type("e")
        #expect(view.string == "abce")
    }

    @Test func aHeldKeyTypesItself() {
        type("a")
        for _ in 0..<3 { view.keyDown(with: keyEvent("a", repeated: true)) }
        #expect(view.string == "aaaa")
    }

    @Test func tabLeavesTheField() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(view)
        type("user")
        view.keyDown(with: keyEvent("\t", code: 48))
        #expect(view.string == "user")
    }
}

@MainActor @Suite struct RecorderTests {
    @Test func recordsOneCombination() {
        _ = NSApplication.shared // Buttons send their action through it.
        let button = RecorderButton()
        var recorded: [Shortcut?] = []
        button.onRecord = { recorded.append($0) }
        func press(_ event: NSEvent) {
            button.performClick(nil)
            #expect(button.isRecording)
            #expect(button.performKeyEquivalent(with: event))
            #expect(!button.isRecording)
        }
        press(keyEvent("v", code: 9, [.control, .option]))
        press(keyEvent("\u{1B}", code: 53))
        press(keyEvent("\u{7F}", code: 51))
        #expect(recorded == [Shortcut(keyCode: 9, modifiers: [.control, .option]), nil])
        #expect(!button.performKeyEquivalent(with: keyEvent("v", code: 9, [.control, .option])))
    }

    @Test func voiceOverReadsTheShortcut() {
        let button = RecorderButton()
        button.shortcut = .defaultToggle
        #expect(button.accessibilityValue() as? String == "Control Shift Space")
        button.shortcut = nil
        #expect(button.accessibilityValue() as? String == "Không có")
    }
}
