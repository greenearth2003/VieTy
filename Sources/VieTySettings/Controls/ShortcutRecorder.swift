import AppKit
import SwiftUI
import VieTyShared

/// A button that shows a shortcut and, once pressed, takes the next key combination. Escape cancels, Delete removes.
struct ShortcutRecorder: NSViewRepresentable {
    let label: String
    let shortcut: Shortcut?
    let onRecord: (Shortcut?) -> Void

    func makeNSView(context: Context) -> RecorderButton { RecorderButton() }

    func updateNSView(_ button: RecorderButton, context: Context) {
        button.onRecord = onRecord
        button.shortcut = shortcut
        button.setAccessibilityLabel(label)
        button.setAccessibilityHelp("Bấm để ghi tổ hợp mới. Nhấn Escape để thôi, Delete để bỏ phím tắt.")
    }
}

final class RecorderButton: NSButton {
    var onRecord: (Shortcut?) -> Void = { _ in }
    var shortcut: Shortcut? { didSet { refresh() } }
    private(set) var isRecording = false { didSet { refresh() } }

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        target = self
        action = #selector(toggleRecording)
        refresh()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }

    @objc private func toggleRecording() {
        isRecording.toggle()
        if isRecording { window?.makeFirstResponder(self) }
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        return super.resignFirstResponder()
    }

    /// Combinations with Control or Command come here first, before the menu can act on them.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        record(event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        isRecording ? record(event) : super.keyDown(with: event)
    }

    private func record(_ event: NSEvent) {
        isRecording = false
        let pressed = Shortcut(keyCode: event.keyCode, eventFlags: event.modifierFlags.rawValue)
        switch event.keyCode {
        case 53 where pressed.modifiers.isEmpty: break
        case 51 where pressed.modifiers.isEmpty: onRecord(nil)
        default: onRecord(pressed)
        }
    }

    private func refresh() {
        title = isRecording ? "Nhấn tổ hợp phím…" : shortcut?.symbols ?? "Không có"
        setAccessibilityValue(isRecording ? "Đang chờ tổ hợp phím" : shortcut?.spokenName ?? "Không có")
    }
}
