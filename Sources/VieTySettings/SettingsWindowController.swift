import AppKit
import SwiftUI

enum SettingsTab: String, CaseIterable {
    case typing, shortcuts, apps, words, status, help

    var title: String {
        switch self {
        case .typing: "Gõ chữ"
        case .shortcuts: "Phím tắt"
        case .apps: "Ứng dụng"
        case .words: "Từ đã học"
        case .status: "Trạng thái"
        case .help: "Trợ giúp"
        }
    }

    var symbol: String {
        switch self {
        case .typing: "keyboard"
        case .shortcuts: "command"
        case .apps: "square.grid.2x2"
        case .words: "character.book.closed"
        case .status: "checkmark.seal"
        case .help: "questionmark.circle"
        }
    }

    var height: CGFloat {
        switch self {
        case .typing: 545
        case .shortcuts: 360
        case .apps: 560
        case .words: 440
        case .status: 560
        case .help: 560
        }
    }

    @ViewBuilder func content(_ model: SettingsModel) -> some View {
        switch self {
        case .typing: TypingPane(model: model)
        case .shortcuts: ShortcutsPane(model: model)
        case .apps: AppsPane(model: model)
        case .words: WordsPane(model: model)
        case .status: StatusPane(model: model)
        case .help: HelpPane(model: model)
        }
    }

    static let width: CGFloat = 580
}

final class SettingsWindowController: NSWindowController {
    init(model: SettingsModel) {
        let tabs = SettingsTabController()
        tabs.tabStyle = .toolbar
        for tab in SettingsTab.allCases {
            let page = NSHostingController(rootView: tab.content(model).frame(width: SettingsTab.width, height: tab.height))
            page.title = tab.title
            page.preferredContentSize = NSSize(width: SettingsTab.width, height: tab.height)
            let item = NSTabViewItem(viewController: page)
            item.label = tab.title
            item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(item)
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.isRestorable = false
        window.center()
        super.init(window: window)
        model.showTab = { [weak tabs] tab in
            tabs?.selectedTabViewItemIndex = SettingsTab.allCases.firstIndex(of: tab) ?? 0
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }
}

/// Resizes the window to each page and keeps its top edge in place.
private final class SettingsTabController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard let window = view.window, let size = tabViewItem?.viewController?.preferredContentSize else { return }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
}
