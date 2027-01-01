import SwiftUI

/// Small explanatory text under a control.
struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Notes under a form section, which SwiftUI would otherwise align to the right.
struct FooterNotes: View {
    let texts: [String]
    init(_ texts: String...) { self.texts = texts }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) { ForEach(texts, id: \.self) { Note($0) } }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A title with a note, for the label of a toggle or picker.
struct NotedLabel: View {
    let title: String, note: String
    init(_ title: String, _ note: String) { (self.title, self.note) = (title, note) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Note(note)
        }
    }
}

struct Warning: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        .font(.callout)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lưu ý: \(text)")
    }
}
