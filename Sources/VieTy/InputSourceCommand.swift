import Carbon
import Foundation
import VieTyShared

/// Command line actions for the install scripts. None of them selects an input source.
/// Only this file prints, because only these actions have a terminal.
enum InputSourceCommand {
    private enum Result: Int32 {
        case done = 0, notRegistered = 2, notEnabled = 3, failed = 4, usage = 64
    }

    static func run(_ command: String) -> Int32 {
        let result: Result = switch command {
        case "--register": register()
        case "--enable": enable()
        case "--status": status()
        default: usage()
        }
        return result.rawValue
    }

    static func refuseToStart(_ reason: String) -> Int32 {
        FileHandle.standardError.write(Data((reason + "\n").utf8))
        return Result.failed.rawValue
    }

    /// Only the two folders in which macOS looks for input methods count.
    static func isInstalled(_ bundle: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let folders = [home.appending(path: "Library/Input Methods"), URL(filePath: "/Library/Input Methods")]
        let folder = bundle.resolvingSymlinksInPath().deletingLastPathComponent().path(percentEncoded: false)
        return bundle.pathExtension == "app"
            && folders.contains { $0.resolvingSymlinksInPath().path(percentEncoded: false).trimmedSlash == folder.trimmedSlash }
    }

    // MARK: - Actions

    private static func register() -> Result {
        guard isInstalled(Bundle.main.bundleURL) else {
            print("Chưa đăng ký: bản này không nằm trong thư mục Input Methods.")
            return .failed
        }
        let code = TISRegisterInputSource(Bundle.main.bundleURL as CFURL)
        // The list decides, because the returned code was wrong at times.
        let isListed = find(includingDisabled: true) != nil
        print(isListed ? "Đã đăng ký với macOS." : "macOS chưa nhận ra VieTy (mã \(code)).")
        return isListed ? .done : .notRegistered
    }

    private static func enable() -> Result {
        guard let source = find(includingDisabled: true) else {
            print("macOS chưa nhận ra VieTy.")
            return .notRegistered
        }
        let code = TISEnableInputSource(source.reference)
        let isEnabled = find(includingDisabled: false) != nil
        print(isEnabled ? "Đã thêm vào Nguồn nhập." : "Chưa thêm được vào Nguồn nhập (mã \(code)).")
        return isEnabled ? .done : .notEnabled
    }

    private static func status() -> Result {
        let source = find(includingDisabled: true)
        let isEnabled = find(includingDisabled: false) != nil
        func yesNo(_ value: Bool) -> String { value ? "có" : "không" }
        func info(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?" }

        print("Bản này: \(Bundle.main.bundleURL.path(percentEncoded: false))")
        print("Phiên bản: \(info("CFBundleShortVersionString")) (\(info("CFBundleVersion")))")
        print("macOS đã nhận ra: \(yesNo(source != nil))")
        print("Đã thêm vào Nguồn nhập: \(yesNo(isEnabled))")
        print("Đang được chọn: \(yesNo(source?.isSelected == true))")
        print("Gõ được chữ Latin cơ bản: \(yesNo(source?.isASCIICapable == true))")
        return source == nil ? .notRegistered : isEnabled ? .done : .notEnabled
    }

    private static func usage() -> Result {
        print("Cách dùng: VieTy --register | --enable | --status")
        return .usage
    }

    private static func find(includingDisabled: Bool) -> InputSource? {
        InputSource.find(id: VieTyIdentifiers.inputMethod, includingDisabled: includingDisabled)
    }
}

private extension String {
    var trimmedSlash: String { count > 1 && hasSuffix("/") ? String(dropLast()) : self }
}
