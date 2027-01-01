import AppKit
import InputMethodKit
import VieTyShared

if let command = CommandLine.arguments.dropFirst().first, command.hasPrefix("--") {
    exit(InputSourceCommand.run(command))
}
// A second copy with the same bundle ID could be started by macOS and serve keys with old code.
guard InputSourceCommand.isInstalled(Bundle.main.bundleURL) else {
    exit(InputSourceCommand.refuseToStart("VieTy chỉ chạy từ thư mục Input Methods."))
}

// The status item needs the application object.
let app = NSApplication.shared
let host = InputHost(store: SettingsStore(), environment: SystemEnvironment())
InputHost.current = host
let statusController = StatusController(host: host)

guard NSClassFromString("VieTyInputController") != nil,
      let connection = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
      let server = IMKServer(name: connection, bundleIdentifier: Bundle.main.bundleIdentifier) else {
    exit(InputSourceCommand.refuseToStart("VieTy không mở được kết nối bộ gõ."))
}
withExtendedLifetime((server, statusController)) { app.run() }
