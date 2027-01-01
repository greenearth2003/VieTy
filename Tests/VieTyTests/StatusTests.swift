import AppKit
import Testing
import VieTyShared
@testable import VieTy

@MainActor @Suite struct StatusTests {
    @Test func nothingIsShownWhileAnotherSourceIsSelected() {
        let typist = Typist()
        let status = StatusController(host: typist.host, isSourceSelected: { false })
        typist.host.toggleMode()
        #expect(status.statusItem == nil)
    }

    /// Without a status item, so nothing shows in the menu bar.
    private func makeStatus(_ typist: Typist, reads: SystemReads = SystemReads(), workspace: NotificationCenter = NotificationCenter(),
                            isSelected: @escaping () -> Bool = { true }) -> StatusController {
        typist.host.store.update { $0.showsStatusItem = false }
        return StatusController(host: typist.host, isSourceSelected: isSelected, reads: reads, workspace: workspace)
    }

    @Test func theTimerWarnsAfterAWhileAndNamesTheHolder() throws {
        let typist = Typist()
        var isOn = true, isSelected = true
        var reads = SystemReads()
        reads.isSecureInputOn = { isOn }
        reads.secureInputHolder = { 50 }
        reads.frontmostProcess = { 60 }
        reads.path = { [50: "/Applications/Keeper.app/Contents/MacOS/Keeper", 60: "/Applications/Editor.app/Contents/MacOS/Editor"][$0] }
        reads.app = { $0 == 50 ? ("org.example.keeper", "Keeper") : (nil, nil) }
        let status = makeStatus(typist, reads: reads, isSelected: { isSelected })
        let timer = try #require(status.timer)
        #expect(timer.timeInterval == 3)
        timer.fire()
        typist.environment.now += 29
        timer.fire()
        #expect(typist.host.secureInputWarning == nil)
        typist.environment.now += 1
        timer.fire()
        #expect(typist.host.secureInputWarning == "Có thể Keeper đang giữ Secure Input. Thoát Keeper để sửa.")
        isOn = false
        timer.fire()
        #expect(typist.host.secureInputWarning == nil)

        isOn = true
        timer.fire()
        typist.environment.now += 30
        timer.fire()
        #expect(typist.host.secureInputWarning != nil)
        isSelected = false
        status.sourceChanged()
        #expect(typist.host.secureInputWarning == nil)
        #expect(!timer.isValid)
        #expect(status.timer == nil)
    }

    @Test func theAppInUseMayKeepSecureInputOn() {
        let typist = Typist()
        var reads = SystemReads()
        reads.isSecureInputOn = { true }
        reads.secureInputHolder = { 50 }
        reads.frontmostProcess = { 60 }
        reads.path = { "/Applications/Browser.app/Contents/\($0)" }
        let status = makeStatus(typist, reads: reads)
        status.checkSecureInput()
        typist.environment.now += 100
        status.checkSecureInput()
        #expect(typist.host.secureInputWarning == nil)
    }

    @Test(arguments: [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification])
    func sleepAndAnotherUserEndTheWord(notification: Notification.Name) {
        let typist = Typist(app: "com.microsoft.Excel")
        let workspace = NotificationCenter()
        let status = makeStatus(typist, workspace: workspace)
        typist.activate()
        typist.type("vieetj")
        #expect(typist.field.marked.location != NSNotFound)
        workspace.post(name: notification, object: nil)
        #expect(typist.field.text == "việt")
        #expect(typist.field.marked.location == NSNotFound)
        withExtendedLifetime(status) {}
    }

    @Test func modesAreShownAsVIAndEN() {
        #expect(InputMode.vietnamese.symbol == "VI")
        #expect(InputMode.english.symbol == "EN")
    }

    /// Shows a real item and a real notice for a moment, so it runs only when asked:
    /// VIETY_SHOW_STATUS=1 scripts/swiftw test --filter StatusTests
    @Test(.enabled(if: ProcessInfo.processInfo.environment["VIETY_SHOW_STATUS"] != nil))
    func theStatusItemFollowsTheMode() async throws {
        _ = NSApplication.shared
        let typist = Typist()
        var isSelected = true
        let status = StatusController(host: typist.host, isSourceSelected: { isSelected })
        let button = try #require(status.statusItem?.button)
        #expect(button.title == "VI")
        button.performClick(nil)
        #expect(button.title == "EN")
        #expect(button.toolTip == "VieTy: Tiếng Anh. Bấm để đổi.")
        typist.host.secureInputWarning = "warning"
        typist.host.toggleMode()
        #expect(button.title == "VI")
        #expect(button.image != nil)
        #expect(button.toolTip == "warning")
        status.checkSecureInput()

        status.notice.show("TextEdit: Tiếng Anh")
        #expect(status.notice.panel.isVisible)
        #expect(!status.notice.panel.canBecomeKey || !status.notice.panel.isKeyWindow)
        #expect(status.notice.panel.frame.width > 100)
        try await settle(1700)
        #expect(!status.notice.panel.isVisible)

        typist.host.store.update { $0.showsStatusItem = false }
        #expect(status.statusItem == nil)
        typist.host.store.update { $0.showsStatusItem = true }
        #expect(status.statusItem != nil)
        isSelected = false
        status.sourceChanged()
        #expect(status.statusItem == nil)
        #expect(typist.host.secureInputWarning == nil)
    }
}
