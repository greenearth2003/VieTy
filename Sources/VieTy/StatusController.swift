import AppKit
import Carbon
import TypingCore
import VieTyShared

/// Everything VieTy shows by itself: the mode in the menu bar, the Secure Input warning and a short notice.
/// It works only while VieTy is the selected input source.
final class StatusController: NSObject {
    private let host: InputHost
    private let isSourceSelected: () -> Bool
    private let reads: SystemReads
    let notice = ModeNotice()
    private(set) var statusItem: NSStatusItem?
    private(set) var timer: Timer?
    private var watch = SecureInputWatch()

    init(host: InputHost,
         isSourceSelected: @escaping () -> Bool = { InputSource.current?.id == VieTyIdentifiers.inputMethod },
         reads: SystemReads = SystemReads(),
         workspace: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.host = host
        self.isSourceSelected = isSourceSelected
        self.reads = reads
        super.init()
        host.onChange = { [weak self] in self?.refreshStatusItem() }
        host.onRememberedMode = { [weak self] mode, app in self?.notice.show("\(AppName.of(bundleID: app)): \(mode.name)") }
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(sourceChanged), name: .init(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil, suspensionBehavior: .deliverImmediately)
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(forgetTypedText), name: name, object: nil)
        }
        sourceChanged()
    }

    @objc private func forgetTypedText() { host.forgetTypedText() }

    @objc func sourceChanged() {
        let isInUse = isSourceSelected()
        if isInUse, timer == nil {
            let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.checkSecureInput() }
            timer.tolerance = 1
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else if !isInUse {
            timer?.invalidate()
            timer = nil
            watch = SecureInputWatch()
            host.secureInputWarning = nil
        }
        refreshStatusItem()
    }

    // MARK: - Status item

    private func refreshStatusItem() {
        guard timer != nil, host.settings.showsStatusItem else {
            statusItem.map(NSStatusBar.system.removeStatusItem)
            statusItem = nil
            return
        }
        let item = statusItem ?? makeStatusItem()
        statusItem = item
        let mode = host.settings.mode
        item.button?.title = mode.symbol
        item.button?.image = host.secureInputWarning == nil ? nil
            : NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Cảnh báo")
        item.button?.toolTip = host.secureInputWarning ?? "VieTy: \(mode.name). Bấm để đổi."
        item.button?.setAccessibilityLabel("VieTy: \(mode.name)")
    }

    private func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.imagePosition = .imageLeading
        item.button?.target = self
        item.button?.action = #selector(toggleMode)
        return item
    }

    @objc private func toggleMode() { host.toggleMode() }

    // MARK: - Secure Input

    func checkSecureInput() {
        let holder = reads.isSecureInputOn() ? reads.secureInputHolder() : nil
        let isInBackground = holder.map { reads.compare(holder: $0, client: reads.frontmostProcess()) == .otherApp } ?? false
        let app = holder.map(reads.app)
        let mustWarn = watch.update(isOn: holder != nil, holder: app?.bundleID,
                                    holderIsInBackground: isInBackground, now: host.hub.environment.now)
        let warning = mustWarn
            ? SecureInputWarning.text(appName: app?.name, path: holder.flatMap(reads.path)) : nil
        guard warning != host.secureInputWarning else { return }
        host.secureInputWarning = warning
        DiagnosticLog.write(warning == nil ? .secureInputWarningHidden : .secureInputWarningShown)
        refreshStatusItem()
    }
}

enum SecureInputWarning {
    /// "Có thể" on purpose: macOS sometimes names the wrong app.
    static func text(appName: String?, path: String?) -> String {
        // A helper process has no name of its own, so the app that contains it is named.
        let bundle = path?.split(separator: "/").first { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }
        guard let bundle, bundle != "loginwindow" else {
            return "Có thể macOS đang giữ Secure Input. Khoá màn hình rồi mở khoá để sửa."
        }
        let name = appName ?? bundle
        return "Có thể \(name) đang giữ Secure Input. Thoát \(name) để sửa."
    }
}

extension InputMode {
    var name: String { self == .vietnamese ? "Tiếng Việt" : "Tiếng Anh" }
    var symbol: String { self == .vietnamese ? "VI" : "EN" }
}
