import Foundation
import VietEngine
import VieTyShared

/// Text the user may send when asking for help. It holds no learned words, no app names from the rules and no typed
/// text, only counts (docs/architecture.md, section 12).
enum StatusReport {
    static func text(status: SystemStatus, settings: TypingSettings, damagedKeys: Set<SettingsKey>) -> String {
        let options = settings.options
        let holder: String = switch status.secureInputHolder {
        case nil: "tắt"
        case .unknown: "bật, chưa rõ ứng dụng giữ"
        case .app(let name): "bật, có thể do \(name) giữ"
        }
        let lines = [
            "VieTy \(version), macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            "Bộ gõ: " + (status.source.map { "đã đăng ký, \($0.isEnabled ? "đã thêm" : "chưa thêm"), "
                + ($0.isSelected ? "đang chọn" : "chưa chọn") } ?? "macOS chưa nhận ra"),
            "Nơi cài: " + list(status.installFolders),
            "Secure Input: " + holder,
            "Bộ gõ khác đang chạy: " + list(status.otherInputApps),
            "Kiểu gõ: \(options.method.rawValue), dấu: \(options.toneStyle.rawValue), khôi phục: \(options.restore.rawValue)",
            "w lẻ: \(onOff(options.standaloneW)), z và dz: \(onOff(options.informalOnsets)), "
                + "nhớ theo ứng dụng: \(onOff(settings.remembersModePerApp))",
            "Phím tắt: \(settings.toggleShortcut?.symbols ?? "không"), \(settings.flipShortcut?.symbols ?? "không")",
            "Quy tắc ứng dụng: \(settings.deliveryPerApp.count), từ đã học: \(settings.learnedWords.count)",
            "Cài đặt không đọc được: " + list(damagedKeys.map(\.rawValue).sorted()),
        ]
        return lines.joined(separator: "\n")
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "bản phát triển"
    }

    private static func list(_ items: [String]) -> String { items.isEmpty ? "không có" : items.joined(separator: ", ") }
    private static func onOff(_ value: Bool) -> String { value ? "bật" : "tắt" }
}
