import AppKit
import VietEngine
import VieTyShared

/// Runs VietEngine on the keys themselves, before any input source sees them. So it shows what VieTy would type even
/// when VieTy is not installed, and never applies accents twice when it is.
final class PracticeTextView: NSTextView {
    var engine = Engine()
    var flipShortcut: Shortcut?
    var onFocusChange: (Bool) -> Void = { _ in }
    /// Where our last edit left the caret. Anywhere else means that the text before it is not our word.
    private var expectedCaret: Int?

    func configure(options: EngineOptions, learned: [String: Verdict], flipShortcut: Shortcut?) {
        if engine.options != options { engine.options = options }
        engine.learned = learned
        self.flipShortcut = flipShortcut
    }

    override func keyDown(with event: NSEvent) {
        if selectedRange() != NSRange(location: expectedCaret ?? -1, length: 0) || !showsCurrentWord { engine.reset() }
        defer { expectedCaret = selectedRange().length == 0 ? selectedRange().location : nil }

        if Shortcut(keyCode: event.keyCode, eventFlags: event.modifierFlags.rawValue) == flipShortcut {
            return apply(engine.toggleRaw().edit)
        }
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else {
            // Undo and deleting by word or line must not meet a correction of ours first.
            if event.keyCode == 51 || event.charactersIgnoringModifiers?.lowercased() == "z" { engine.reset() }
            apply(engine.commit().edit)
            return super.keyDown(with: event)
        }
        switch event.keyCode {
        case 48:
            apply(engine.commit().edit)
            event.modifierFlags.contains(.shift) ? window?.selectPreviousKeyView(nil) : window?.selectNextKeyView(nil)
        case 51 where selectedRange().length == 0:
            let output = engine.backspace()
            output.key == .consume ? apply(output.edit) : deleteBackward(nil)
        case 36, 76:
            apply(engine.handle("\n").edit)
            insertNewline(nil)
        default:
            guard let character = event.characters?.first, Self.isPrintable(character) else {
                apply(engine.commit().edit)
                return super.keyDown(with: event)
            }
            type(character, origin: event.isARepeat ? .autoRepeat : event.modifierFlags.contains(.numericPad) ? .keypad : .press)
        }
    }

    private func type(_ character: Character, origin: KeyOrigin) {
        let output = engine.handle(character, origin: origin)
        apply(output.edit)
        if output.key == .passThrough { insertText(String(character), replacementRange: selectedRange()) }
    }

    private func apply(_ edit: TextEdit) {
        guard !edit.isEmpty else { return }
        let selection = selectedRange()
        let count = min(edit.deleteCount, selection.location)
        insertText(edit.insert, replacementRange: NSRange(location: selection.location - count, length: count + selection.length))
    }

    private var showsCurrentWord: Bool {
        (string as NSString).substring(to: selectedRange().location).hasSuffix(engine.currentText)
    }

    /// Arrows and function keys arrive as private characters from U+F700.
    private static func isPrintable(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value) }
    }

    // MARK: Placeholder and focus

    var placeholder = "" {
        didSet {
            setAccessibilityPlaceholderValue(placeholder)
            needsDisplay = true
        }
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty else { return }
        let origin = NSPoint(x: textContainerInset.width + (textContainer?.lineFragmentPadding ?? 0), y: textContainerInset.height)
        let area = NSRect(origin: origin, size: NSSize(width: bounds.width - 2 * origin.x, height: bounds.height - origin.y))
        placeholder.draw(in: area, withAttributes: [.font: font as Any, .foregroundColor: NSColor.placeholderTextColor])
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocusChange(true) }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted { onFocusChange(false) }
        return accepted
    }
}
