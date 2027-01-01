import SwiftUI
import VietEngine
import VieTyShared

struct PracticeField: View {
    let settings: TypingSettings
    @State private var isFocused = false

    var body: some View {
        Editor(settings: settings, isFocused: $isFocused)
            .frame(height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(isFocused ? Color(nsColor: .keyboardFocusIndicatorColor) : Color(nsColor: .separatorColor),
                                  lineWidth: isFocused ? 3 : 1)
            }
    }

    private struct Editor: NSViewRepresentable {
        let settings: TypingSettings
        @Binding var isFocused: Bool

        func makeNSView(context: Context) -> NSScrollView {
            let text = PracticeTextView(frame: .zero)
            text.font = .systemFont(ofSize: 15)
            text.textContainerInset = NSSize(width: 4, height: 7)
            text.isRichText = false
            text.allowsUndo = true
            text.autoresizingMask = [.width]
            // Anything that rewrites text on its own would hide what the engine does.
            text.isAutomaticTextReplacementEnabled = false
            text.isAutomaticSpellingCorrectionEnabled = false
            text.isAutomaticQuoteSubstitutionEnabled = false
            text.isAutomaticDashSubstitutionEnabled = false
            text.isContinuousSpellCheckingEnabled = false
            text.setAccessibilityLabel("Ô gõ thử")
            text.onFocusChange = { focused in DispatchQueue.main.async { isFocused = focused } }

            let scroll = NSScrollView()
            scroll.documentView = text
            scroll.hasVerticalScroller = true
            scroll.autohidesScrollers = true
            scroll.drawsBackground = true
            return scroll
        }

        func updateNSView(_ scroll: NSScrollView, context: Context) {
            guard let text = scroll.documentView as? PracticeTextView else { return }
            text.configure(options: settings.options, learned: settings.learnedVerdicts, flipShortcut: settings.flipShortcut)
            let sample = settings.options.method == .telex ? "Tieengs Vieetj raats ddepj" : "Tie6ng1 Vie6t5 ra6t1 d9e5p"
            text.placeholder = "Gõ thử: \(sample)"
        }
    }
}
