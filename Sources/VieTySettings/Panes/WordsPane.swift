import SwiftUI
import VietEngine
import VieTyShared

struct LearnedWord: Identifiable, Equatable {
    let keys: String, language: Language, text: String
    var id: String { keys }

    /// Sorted by keys; `search` matches the keys or the text.
    static func list(_ settings: TypingSettings, search: String = "") -> [LearnedWord] {
        settings.learnedWords.map { keys, language in
            LearnedWord(keys: keys, language: language, text: language == .english
                ? keys : Engine.compose(keys, options: settings.options)?.text ?? keys)
        }
        .filter { search.isEmpty || $0.keys.localizedCaseInsensitiveContains(search) || $0.text.localizedCaseInsensitiveContains(search) }
        .sorted { $0.keys < $1.keys }
    }
}

struct WordsPane: View {
    @ObservedObject var model: SettingsModel
    @State private var selection = Set<String>()
    @State private var search = ""
    @State private var asksToClear = false

    private var isEmpty: Bool { model.settings.learnedWords.isEmpty }

    var body: some View {
        let words = LearnedWord.list(model.settings, search: search)
        VStack(alignment: .leading, spacing: 12) {
            Note("Khi bạn dùng phím tắt “Đổi lại từ vừa gõ” cho một từ đã gõ xong, VieTy nhớ lựa chọn đó cho lần sau. Danh sách chỉ nằm trên máy này.")
            TextField("Tìm từ", text: $search, prompt: Text("Tìm từ")).textFieldStyle(.roundedBorder).disabled(isEmpty)
            Table(words, selection: $selection) {
                TableColumn("Phím đã gõ", value: \.keys)
                TableColumn("Kết quả", value: \.text)
                TableColumn("Hiểu là") { Text($0.language == .english ? "Tiếng Anh" : "Tiếng Việt") }
            }
            .onDeleteCommand(perform: deleteSelected)
            .accessibilityLabel("Từ đã học")
            .overlay {
                if words.isEmpty {
                    Text(isEmpty ? "Chưa có từ nào" : "Không tìm thấy từ nào").foregroundStyle(.secondary)
                }
            }
            HStack {
                Button("Xoá từ đã chọn", action: deleteSelected).disabled(selection.isEmpty)
                Spacer()
                Button("Xoá tất cả…") { asksToClear = true }.disabled(isEmpty)
            }
        }
        .padding(20)
        .confirmationDialog("Xoá tất cả từ đã học?", isPresented: $asksToClear) {
            Button("Xoá tất cả", role: .destructive) { model.update { $0.learnedWords = [:] } }
            Button("Thôi", role: .cancel) {}
        } message: {
            Text("Bạn không thể hoàn tác việc này.")
        }
    }

    private func deleteSelected() {
        model.update { for keys in selection { $0.learnedWords[keys] = nil } }
        selection = []
    }
}
