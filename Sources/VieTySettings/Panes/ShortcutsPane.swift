import AppKit
import SwiftUI
import VieTyShared

struct ShortcutsPane: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                ShortcutRow(model: model, title: "Chuyển tiếng Việt và tiếng Anh",
                            note: "Đổi chế độ ngay trong VieTy, không đổi nguồn nhập của macOS.",
                            path: \.toggleShortcut, standard: .defaultToggle)
                ShortcutRow(model: model, title: "Đổi lại từ vừa gõ",
                            note: "Đổi qua lại giữa chữ có dấu và các phím đã gõ. Nếu đổi sau khi gõ xong từ, VieTy sẽ nhớ lựa chọn đó.",
                            path: \.flipShortcut, standard: .defaultFlip)
            } footer: {
                FooterNotes("Bấm vào ô phím tắt rồi nhấn tổ hợp mới. Nhấn Escape để thôi, Delete để bỏ phím tắt.")
            }
            Section {
                Toggle(isOn: model.binding(\.showsStatusItem)) {
                    NotedLabel("Hiện chế độ gõ trên thanh menu", "Bấm vào biểu tượng đó cũng đổi được tiếng Việt và tiếng Anh.")
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct ShortcutRow: View {
    @ObservedObject var model: SettingsModel
    let title: String, note: String
    let path: WritableKeyPath<TypingSettings, Shortcut?>
    let standard: Shortcut
    @State private var problem: SettingsModel.ShortcutProblem?

    private var shortcut: Shortcut? { model.settings[keyPath: path] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                NotedLabel(title, note)
                Spacer(minLength: 0)
                ShortcutRecorder(label: title, shortcut: shortcut, onRecord: save)
                    .frame(width: 150)
                Button("Mặc định") { save(standard) }
                    .disabled(shortcut == standard)
                    .accessibilityLabel("Dùng lại phím tắt mặc định: \(title)")
            }
            if let problem = problem ?? model.systemConflict(shortcut) { Warning(problem.message) }
        }
    }

    private func save(_ shortcut: Shortcut?) {
        problem = model.setShortcut(shortcut, at: path)
        guard let message = problem?.message else { return }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
