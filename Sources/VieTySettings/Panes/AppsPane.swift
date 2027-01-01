import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VieTyShared

struct AppsPane: View {
    @ObservedObject var model: SettingsModel

    private var rules: [AppInfo] {
        model.settings.deliveryPerApp.keys.map(AppInfo.init(bundleID:))
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: model.binding(\.remembersModePerApp)) {
                    NotedLabel("Nhớ tiếng Việt hay tiếng Anh theo ứng dụng",
                               "Khi bạn quay lại một ứng dụng, VieTy dùng chế độ bạn đã chọn ở đó.")
                }
                if !model.settings.modePerApp.entries.isEmpty {
                    LabeledContent("Đang nhớ \(model.settings.modePerApp.entries.count) ứng dụng") {
                        Button("Quên hết") { model.update { $0.modePerApp.forgetAll() } }
                    }
                }
            }
            Section {
                if rules.isEmpty {
                    Note("Chưa có quy tắc riêng. VieTy tự chọn cách gõ cho mọi ứng dụng.")
                }
                ForEach(rules) { AppRuleRow(app: $0, model: model) }
                AddAppMenu { bundleID in
                    model.update { $0.deliveryPerApp[bundleID] = $0.deliveryPerApp[bundleID] ?? .automatic }
                }
            } header: {
                Text("Cách gõ trong từng ứng dụng")
            } footer: {
                FooterNotes(
                    "Vì sao có chữ bị gạch chân? Một số ứng dụng không cho VieTy biết chắc chữ nào đang nằm trước con trỏ. Ở đó VieTy gạch chân từ đang gõ và chỉ ghi vào khi gõ xong, để không làm hỏng văn bản.",
                    "Thay đổi có hiệu lực từ từ tiếp theo. Với ứng dụng điều khiển máy từ xa, hãy chọn “Tắt VieTy” nếu máy bên kia đã có bộ gõ.")
            }
        }
        .formStyle(.grouped)
    }
}

struct AppInfo: Identifiable {
    let bundleID: String, name: String, icon: NSImage
    var id: String { bundleID }

    init(bundleID: String) {
        self.bundleID = bundleID
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            icon = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            name = bundleID
            icon = NSWorkspace.shared.icon(for: .application)
        }
    }
}

private struct AppRuleRow: View {
    let app: AppInfo
    let model: SettingsModel

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: app.icon).resizable().frame(width: 24, height: 24).accessibilityHidden(true)
            Text(app.name).lineLimit(1).truncationMode(.middle).help(app.bundleID)
            Spacer(minLength: 8)
            Picker("Cách gõ trong \(app.name)", selection: Binding(
                get: { model.settings.delivery(for: app.bundleID) },
                set: { choice in model.update { $0.deliveryPerApp[app.bundleID] = choice } })) {
                Text("Tự động").tag(DeliveryChoice.automatic)
                Text("Không gạch chân").tag(DeliveryChoice.direct)
                Text("Có gạch chân").tag(DeliveryChoice.marked)
                Text("Tắt VieTy").tag(DeliveryChoice.off)
            }
            .labelsHidden()
            .fixedSize()
            Button { model.update { $0.deliveryPerApp[app.bundleID] = nil } } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Xoá quy tắc")
            .accessibilityLabel("Xoá quy tắc cho \(app.name)")
        }
    }
}

private struct AddAppMenu: View {
    let add: (String) -> Void

    var body: some View {
        Menu("Thêm ứng dụng") {
            ForEach(running) { app in Button(app.name) { add(app.bundleID) } }
            Divider()
            Button("Chọn ứng dụng khác…", action: choose)
        }
        .fixedSize()
    }

    private var running: [AppInfo] {
        let ids = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleIdentifier)
        return Set(ids).subtracting([VieTyIdentifiers.settingsApp]).map(AppInfo.init(bundleID:))
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.prompt = "Thêm"
        if panel.runModal() == .OK, let bundleID = panel.url.flatMap(Bundle.init(url:))?.bundleIdentifier { add(bundleID) }
    }
}
