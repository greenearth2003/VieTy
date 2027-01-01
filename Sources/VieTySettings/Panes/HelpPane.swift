import SwiftUI

struct HelpPane: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Text("Secure Input là lớp bảo vệ của macOS. Khi bạn gõ mật khẩu, macOS chặn các chương trình khác đọc phím. Trong ô mật khẩu, VieTy để nguyên mọi phím và không ghi lại gì.")
                    .fixedSize(horizontal: false, vertical: true)
                LabeledContent("Lúc này", value: SecureInputText.short(model.status.secureInputHolder))
            } header: {
                Text("Không gõ được dấu? Có thể do Secure Input")
            }
            Section("Khi nào có vấn đề") {
                Text("Đôi khi một ứng dụng bật Secure Input rồi quên tắt. Khi đó bạn có thể không gõ được dấu, hoặc không chọn được VieTy trên thanh menu, dù không ở ô mật khẩu.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section("Cách xử lý") {
                Step(1, "Rời khỏi ô mật khẩu, hoặc đóng trang web đang hỏi mật khẩu.")
                Step(2, "Nếu dùng Terminal, mở menu Terminal và bỏ chọn “Secure Keyboard Entry”. iTerm2 cũng có mục này.")
                Step(3, "Thoát hẳn ứng dụng có tên ở dòng “Lúc này” rồi mở lại. Tên này do macOS báo và đôi khi không đúng.")
                Step(4, "Nếu vẫn không được, khoá màn hình rồi mở khoá, hoặc đăng xuất rồi đăng nhập lại.")
            }
            Section {
                Note("VieTy không thể tự tắt Secure Input của ứng dụng khác.")
            }
        }
        .formStyle(.grouped)
        .refreshesStatus(model)
    }
}

private struct Step: View {
    let number: Int, text: String
    init(_ number: Int, _ text: String) { (self.number, self.text) = (number, text) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number).").monospacedDigit().foregroundStyle(.secondary)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
