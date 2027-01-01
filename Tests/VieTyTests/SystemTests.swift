import AppKit
import Carbon
import InputMethodKit
import Testing
import TypingCore
import VieTyShared
@testable import VieTy

@MainActor @Suite struct SystemTests {
    private static let project = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func plist(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.project.appending(path: "Resources/\(name)"))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    /// These names are fixed since the first install. macOS would treat another one as a new input method.
    @Test func theBundleNamesMatchTheCode() throws {
        let info = try plist("Info.plist")
        #expect(VieTyIdentifiers.inputMethod == "org.viety.inputmethod.VieTy")
        #expect(info["CFBundleIdentifier"] as? String == VieTyIdentifiers.inputMethod)
        #expect(info["TISInputSourceID"] as? String == VieTyIdentifiers.inputMethod)
        #expect(info["InputMethodConnectionName"] as? String == VieTyIdentifiers.inputMethod + "_Connection")
        let controller = try #require(info["InputMethodServerControllerClass"] as? String)
        #expect(NSClassFromString(controller) === VieTyInputController.self)
        #expect(info["LSBackgroundOnly"] == nil)
        for file in [info["tsInputMethodIconFileKey"] as? String, (info["CFBundleIconFile"] as? String).map { $0 + ".icns" }] {
            let path = Self.project.appending(path: "Resources/" + (try #require(file))).path(percentEncoded: false)
            #expect(FileManager.default.fileExists(atPath: path))
        }
        #expect(try plist("VieTySettings-Info.plist")["CFBundleIdentifier"] as? String == VieTyIdentifiers.settingsApp)
    }

    @Test func onlyACopyInAnInputMethodsFolderMayStart() {
        let home = URL(filePath: "/Users/someone")
        func isInstalled(_ path: String) -> Bool { InputSourceCommand.isInstalled(URL(filePath: path), home: home) }
        #expect(isInstalled("/Users/someone/Library/Input Methods/VieTy.app"))
        #expect(isInstalled("/Library/Input Methods/VieTy.app/"))
        #expect(!isInstalled("/Users/someone/project/dist/VieTy.app"))
        #expect(!isInstalled("/Users/other/Library/Input Methods/VieTy.app"))
        #expect(!isInstalled("/Library/Input Methods/VieTy.bundle-staging"))
        #expect(!isInstalled("/Library/Input Methods/Old/VieTy.app"))
    }

    @Test func theSystemAnswersWithoutPermission() {
        let environment = SystemEnvironment()
        let first = environment.now
        #expect(environment.now >= first)
        #expect(environment.secureInputHolder(forClient: nil) == .unknown)
        #expect(RunningProcess.path(getpid())?.isEmpty == false)
        #expect(RunningProcess.path(-1) == nil)
        #expect(SystemReads().compare(holder: getpid(), client: getpid()) == .clientApp)
        #expect(SystemReads().compare(holder: getpid(), client: nil) == .unknown)
    }

    /// The user may be clicking or in a password field meanwhile, so the system is asked before and after.
    @Test func theAnswersAreThoseOfTheSystem() {
        func clicks() -> UInt64 {
            UInt64(CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown))
                + UInt64(CGEventSource.counterForEventType(.combinedSessionState, eventType: .rightMouseDown))
        }
        let environment = SystemEnvironment()
        let before = (clicks(), IsSecureEventInputEnabled())
        let answer = (environment.mouseDownCount, environment.isSecureInputOn)
        let after = (clicks(), IsSecureEventInputEnabled())
        #expect((before.0...after.0).contains(answer.0))
        #expect([before.1, after.1].contains(answer.1))
    }

    @Test func theHolderIsComparedWithTheAppThatIsTypedIn() {
        var reads = SystemReads()
        var holder: pid_t? = 50
        reads.secureInputHolder = { holder }
        reads.processes = { $0 == "org.example.browser" ? [60, 61] : [] }
        reads.path = { id in
            switch id {
            case 50: "/Applications/Keeper.app/Contents/MacOS/Keeper"
            case 60, 62: "/Applications/Browser.app/Contents/Helpers/\(id)"
            case 61: "/Applications/Second Copy.app/Contents/MacOS/Browser"
            default: nil
            }
        }
        let environment = SystemEnvironment(reads: reads)
        func answer() -> SecureInputHolder { environment.secureInputHolder(forClient: "org.example.browser") }
        #expect(answer() == .otherApp)
        for id: pid_t in [61, 62] {
            holder = id
            #expect(answer() == .clientApp, "another copy of the app, or a helper inside its bundle")
        }
        holder = 99
        #expect(answer() == .unknown)
        holder = nil
        #expect(answer() == .unknown)
        holder = 50
        #expect(environment.secureInputHolder(forClient: "org.example.closed") == .unknown)
        #expect(environment.secureInputHolder(forClient: nil) == .unknown)
    }

    // MARK: Scripts

    /// Runs `source_state` of the uninstall script with a stand-in for VieTy.
    private func sourceState(of program: String?) throws -> String {
        let folder = FileManager.default.temporaryDirectory.appending(path: "viety-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "program").path(percentEncoded: false)
        if let program {
            try #require(FileManager.default.createFile(atPath: file, contents: Data("#!/bin/bash\n\(program)\n".utf8),
                                                        attributes: [.posixPermissions: 0o755]))
        }
        let bash = Process(), output = Pipe()
        bash.executableURL = URL(filePath: "/bin/bash")
        bash.arguments = ["-euo", "pipefail", "-c", "ROOT=/nowhere; source \"$0\"; source_state \"$1\"",
                          Self.project.appending(path: "scripts/viety-common.sh").path(percentEncoded: false), file]
        bash.standardOutput = output
        try bash.run()
        bash.waitUntilExit()
        #expect(bash.terminationStatus == 0)
        return String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    }

    /// Removing the bundle while macOS still lists the source leaves an empty entry in the input menu.
    @Test func onlyAClearAnswerLetsTheUninstallerContinue() throws {
        #expect(try sourceState(of: "[[ $1 == --status ]] && exit 0; exit 9") == "enabled\n")
        #expect(try sourceState(of: "exit 2") == "disabled\n")
        #expect(try sourceState(of: "echo text; exit 3") == "disabled\n")
        for broken in ["exit 1", "exit 4", "exit 64", "kill -9 $$"] {
            #expect(try sourceState(of: broken) == "unknown\n", "\(broken)")
        }
        #expect(try sourceState(of: nil) == "unknown\n")
        let script = try String(contentsOf: Self.project.appending(path: "scripts/uninstall.sh"), encoding: .utf8)
        #expect(script.contains("case \"$(source_state "))
    }

    @Test func theNoticeOfTheWordListShipsWithTheApp() throws {
        let notice = try String(contentsOf: Self.project.appending(path: "Resources/ESDB-notice.txt"), encoding: .utf8)
        #expect(notice.contains("Copyright"))
        let script = try String(contentsOf: Self.project.appending(path: "scripts/build-app.sh"), encoding: .utf8)
        #expect(script.contains("Resources/ESDB-notice.txt"))
    }

    @Test func theWarningNamesTheAppToQuit() {
        #expect(SecureInputWarning.text(appName: nil, path: "/Applications/Some App.app/Contents/Helpers/Inner.app/x")
            == "Có thể Some App đang giữ Secure Input. Thoát Some App để sửa.")
        for path in [nil, "/usr/libexec/thing", "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow"] {
            #expect(SecureInputWarning.text(appName: "loginwindow", path: path).contains("Khoá màn hình"))
        }
    }
}
