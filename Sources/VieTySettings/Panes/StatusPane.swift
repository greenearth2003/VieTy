import AppKit
import SwiftUI

struct StatusPane: View {
    @ObservedObject var model: SettingsModel
    @State private var showsReport = false

    private var status: SystemStatus { model.status }

    var body: some View {
        Form {
            Section("Bộ gõ VieTy") {
                StatusRow("macOS đã nhận ra VieTy", isGood: status.source != nil, good: "Rồi", bad: "Chưa")
                StatusRow("Đã thêm vào Nguồn nhập", isGood: status.source?.isEnabled == true, good: "Rồi", bad: "Chưa")
                StatusRow("Đang được chọn", isGood: status.source?.isSelected == true, good: "Có", bad: "Không")
                LabeledContent("Nơi cài", value: status.installFolders.isEmpty ? "Chưa cài" : status.installFolders.joined(separator: "\n"))
                if status.installFolders.count > 1 { Warning("Có hai bản VieTy. Hãy chỉ giữ lại một bản.") }
                if status.source?.isEnabled != true {
                    HStack {
                        Note("Vào “Bàn phím”, bấm “Sửa” ở mục “Nguồn nhập”, rồi thêm VieTy trong nhóm “Tiếng Việt”.")
                        Spacer(minLength: 12)
                        Button("Mở cài đặt Bàn phím") { Self.openKeyboardSettings() }
                    }
                }
            }
            Section("Những thứ ảnh hưởng đến việc gõ") {
                LabeledContent("Secure Input") {
                    HStack {
                        Text(SecureInputText.short(status.secureInputHolder))
                        Button("Tìm hiểu") { model.showTab(.help) }.accessibilityLabel("Tìm hiểu về Secure Input")
                    }
                }
                StatusRow("Bộ gõ khác đang chạy", isGood: status.otherInputApps.isEmpty,
                          good: "Không có", bad: status.otherInputApps.joined(separator: ", "))
                if !status.otherInputApps.isEmpty { Warning("Hai bộ gõ chạy cùng lúc có thể làm chữ bị lặp hoặc sai dấu. Hãy thoát bộ gõ kia.") }
                if !model.damagedKeys.isEmpty { Warning("Một số cài đặt đã lưu không đọc được nên VieTy bỏ qua phần đó.") }
            }
            Section {
                LabeledContent("Phiên bản", value: StatusReport.version)
                Toggle(isOn: Binding(get: { model.writesDetailedLog }, set: { model.writesDetailedLog = $0 })) {
                    NotedLabel("Ghi nhật ký chi tiết trong 10 phút",
                               "Cứ 30 giây ghi một lần: tên ứng dụng và số lần VieTy đưa chữ vào theo từng cách. Không ghi chữ, phím hay lúc gõ từng từ. Nhật ký nằm trong Console, mục org.viety.")
                }
                DisclosureGroup("Báo cáo để nhờ hỗ trợ", isExpanded: $showsReport) {
                    Text(model.report).font(.callout.monospaced()).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        Note("Báo cáo không chứa chữ bạn đã gõ. VieTy không tự gửi đi đâu.")
                        Spacer(minLength: 12)
                        Button("Sao chép") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(model.report, forType: .string)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .refreshesStatus(model)
    }

    private static func openKeyboardSettings() {
        URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension").map { _ = NSWorkspace.shared.open($0) }
    }
}

enum SecureInputText {
    static func short(_ holder: SystemStatus.Holder?) -> String {
        switch holder {
        case nil: "Đang tắt"
        case .unknown: "Đang bật"
        case .app(let name): "Đang bật, có thể do \(name)"
        }
    }
}

private struct StatusRow: View {
    let title: String, isGood: Bool, value: String

    init(_ title: String, isGood: Bool, good: String, bad: String) {
        (self.title, self.isGood, value) = (title, isGood, isGood ? good : bad)
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                Text(value)
                Image(systemName: isGood ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(isGood ? .green : .orange)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    /// Reads the state again every two seconds while the page is on screen.
    func refreshesStatus(_ model: SettingsModel) -> some View {
        task {
            while !Task.isCancelled {
                model.refreshStatus()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}
