import AppKit

/// A line of text under the menu bar for a moment. It never takes the focus or a click.
final class ModeNotice {
    private static let duration: TimeInterval = 1.5
    private let label = NSTextField(labelWithString: "")
    private(set) lazy var panel = makePanel()
    private var hiding: DispatchWorkItem?

    func show(_ text: String) {
        label.stringValue = text
        label.sizeToFit()
        let size = NSSize(width: label.frame.width + 32, height: label.frame.height + 20)
        label.setFrameOrigin(NSPoint(x: 16, y: 10))
        guard let area = NSScreen.main?.visibleFrame else { return }
        panel.setFrame(NSRect(x: area.maxX - size.width - 12, y: area.maxY - size.height - 12,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()

        hiding?.cancel()
        let hiding = DispatchWorkItem { [panel] in panel.orderOut(nil) }
        self.hiding = hiding
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration, execute: hiding)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 10
        background.layer?.masksToBounds = true
        label.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        background.addSubview(label)
        panel.contentView = background
        return panel
    }
}
