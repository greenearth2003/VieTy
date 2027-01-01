import AppKit
import VieTyShared

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        let window = SettingsWindowController(model: SettingsModel(store: SettingsStore(), system: .live))
        self.window = window
        window.showWindow(nil)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
