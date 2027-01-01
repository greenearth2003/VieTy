import AppKit
import InputMethodKit
import TypingCore
import VieTyShared

/// One per text field that macOS connects. It only translates between IMK and a `TypingSession`.
/// The explicit name must match InputMethodServerControllerClass in Info.plist.
@objc(VieTyInputController)
class VieTyInputController: IMKInputController {
    private let host: InputHost = InputHost.current
    private let session = TypingSession(hub: InputHost.current.hub)
    private(set) var bundleID: String?
    private var cleanup: DispatchWorkItem?

    /// With keyDown alone, IMK itself reports clicks outside marked text through `commitComposition`.
    override func recognizedEvents(_ sender: Any!) -> Int { Int(NSEvent.EventTypeMask.keyDown.rawValue) }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard Thread.isMainThread, let event, event.type == .keyDown,
              let client = IMKClientAdapter(sender: sender, controller: self) else { return false }
        // macOS does not always announce the field first.
        if host.activeController !== self { becomeActive(client) }
        return session.handle(KeyInput(event), client: client) == .handled
    }

    // MARK: - Lifecycle

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        onMainThread { [self] in
            guard let client = IMKClientAdapter(sender: sender, controller: self) else { return }
            becomeActive(client)
            session.activate(client: client)
        }
    }

    override func deactivateServer(_ sender: Any!) {
        onMainThread { [self] in
            if let client = IMKClientAdapter(sender: sender, controller: self) { session.deactivate(client: client) }
            if host.activeController === self { host.activeController = nil }
            // WebKit may come back in a moment. After that no typed text may stay in memory.
            let cleanup = DispatchWorkItem { [weak self] in self?.session.forgetEverything() }
            self.cleanup?.cancel()
            self.cleanup = cleanup
            DispatchQueue.main.asyncAfter(deadline: .now() + TypingSession.resumeWindow, execute: cleanup)
        }
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        onMainThread { [self] in
            guard let client = IMKClientAdapter(sender: sender, controller: self) else { return }
            session.commitComposition(client: client)
        }
    }

    override func inputControllerWillClose() {
        onMainThread { [self] in
            cleanup?.cancel()
            session.forgetEverything()
        }
        super.inputControllerWillClose()
    }

    private func becomeActive(_ client: IMKClientAdapter) {
        cleanup?.cancel()
        cleanup = nil
        bundleID = client.bundleID
        host.activeController = self
    }

    /// Writes an underlined word and closes it. Used before a mode change that no key caused.
    func closeWord() {
        guard let client = IMKClientAdapter(sender: nil, controller: self) else { return }
        session.commitComposition(client: client)
    }

    func forgetEverything() {
        closeWord()
        session.forgetEverything()
    }

    /// IMK calls on the main thread. Should that ever change, a late callback is better than a crash.
    private func onMainThread(_ body: @escaping () -> Void) {
        if Thread.isMainThread { body() } else { DispatchQueue.main.async(execute: body) }
    }

    // MARK: - Menu

    override func menu() -> NSMenu! { InputMenu.make(host.menuState(for: bundleID), target: self) }

    // IMK passes a dictionary, not the menu item, so every command has its own method.
    @objc func useVietnamese(_ sender: Any?) { host.setMode(.vietnamese, from: self) }
    @objc func useEnglish(_ sender: Any?) { host.setMode(.english, from: self) }
    @objc func useTelex(_ sender: Any?) { host.store.update { $0.options.method = .telex } }
    @objc func useVNI(_ sender: Any?) { host.store.update { $0.options.method = .vni } }
    @objc func deliverAutomatically(_ sender: Any?) { host.setDelivery(.automatic, for: bundleID) }
    @objc func deliverWithoutUnderline(_ sender: Any?) { host.setDelivery(.direct, for: bundleID) }
    @objc func deliverWithUnderline(_ sender: Any?) { host.setDelivery(.marked, for: bundleID) }
    @objc func turnOffInApp(_ sender: Any?) { host.setDelivery(.off, for: bundleID) }
    @objc func openSettings(_ sender: Any?) { SettingsApp.open() }
}

extension KeyInput {
    init(_ event: NSEvent) {
        self.init(keyCode: event.keyCode, characters: event.characters,
                  modifiers: KeyModifiers(rawValue: event.modifierFlags.rawValue), isRepeat: event.isARepeat)
    }
}

enum SettingsApp {
    static func open() {
        let app = Bundle.main.bundleURL.appending(path: "Contents/Helpers/VieTySettings.app")
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if error != nil { DiagnosticLog.write(.settingsAppDidNotOpen) }
        }
    }
}
