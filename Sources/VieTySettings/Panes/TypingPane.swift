import SwiftUI
import VietEngine
import VieTyShared

struct TypingPane: View {
    @ObservedObject var model: SettingsModel

    private var options: EngineOptions { model.settings.options }

    var body: some View {
        Form {
            Section {
                Picker("Kiểu gõ", selection: model.binding(\.options.method)) {
                    Text("Telex").tag(TypingMethod.telex)
                    Text("VNI").tag(TypingMethod.vni)
                }
                .pickerStyle(.segmented)
                Picker("Đặt dấu thanh", selection: model.binding(\.options.toneStyle)) {
                    Text("hòa, thúy").tag(ToneStyle.traditional)
                    Text("hoà, thuý").tag(ToneStyle.modern)
                }
                .pickerStyle(.segmented)
            }
            Section {
                Picker(selection: model.binding(\.options.restore)) {
                    Text("Nhiều").tag(RestorePolicy.full)
                    Text("Vừa").tag(RestorePolicy.illegalOnly)
                    Text("Tắt").tag(RestorePolicy.off)
                } label: {
                    Text("Giữ nguyên từ tiếng Anh")
                }
                .pickerStyle(.segmented)
                Note(RestoreExplanation.text(for: options))
            }
            Section {
                Toggle(isOn: model.binding(\.options.standaloneW)) {
                    NotedLabel("Gõ w thành ư", options.method == .telex
                        ? "Ví dụ “tw” thành “tư”. Trong Excel và Google Sheets, chữ w đầu ô có thể bị mất."
                        : "Chỉ dùng với kiểu Telex.")
                }
                .disabled(options.method != .telex)
                Toggle(isOn: model.binding(\.options.informalOnsets)) {
                    NotedLabel("Cho phép âm đầu z và dz", "Để gõ các từ như zậy, dzô.")
                }
            }
            Section {
                PracticeField(settings: model.settings)
                Note("Ô này dùng ngay các lựa chọn ở trên, kể cả khi bạn chưa bật VieTy.")
            } header: {
                Text("Gõ thử")
            }
        }
        .formStyle(.grouped)
    }
}

/// The examples are typed through the engine, so they always show what really happens.
enum RestoreExplanation {
    static func text(for options: EngineOptions) -> String {
        guard options.method == .telex else {
            return "Kiểu VNI chỉ thêm dấu khi bạn gõ phím số, nên từ tiếng Anh ít khi bị đổi."
        }
        let examples = ["data", "docs"].map { keys in
            let text = result(of: keys, options: options)
            return text == keys ? "“\(keys)” giữ nguyên" : "“\(keys)” thành “\(text)”"
        }.joined(separator: ", ")
        let rule = switch options.restore {
        case .full: "Gõ xong một từ tiếng Anh thì VieTy trả lại đúng các phím bạn gõ."
        case .illegalOnly: "VieTy chỉ trả lại những từ không thể là tiếng Việt."
        case .off: "VieTy không trả lại từ nào."
        }
        return "\(rule) Ví dụ: \(examples)."
    }

    static func result(of keys: String, options: EngineOptions) -> String {
        var engine = Engine(options: options)
        for key in keys { _ = engine.handle(key) }
        return engine.handle(" ").committed?.text ?? keys
    }
}
