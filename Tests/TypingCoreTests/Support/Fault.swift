import Foundation
import Testing

/// One way in which a fake app misbehaves. Faults can be combined. See docs/architecture.md, section 13.1.
enum Fault: Hashable, CustomTestStringConvertible {
    /// Inserts at the caret whatever range it was given: old Qt, LibreOffice.
    case ignoresRanges
    case noDocumentAccess
    /// Claims document access, reports caret 0 and no text: Warp.
    case zeroCaretNoText
    /// Only insertions at the caret show at once. Everything else shows when the page has answered.
    case chromiumCache(TimeInterval)
    /// The same, but every change is answered separately, so the report can also go back in time.
    case chromiumAnswersOneByOne(TimeInterval)
    /// Replacements stay invisible until the app gets a real key: reported for Claude desktop.
    case staleUntilPlainKey
    /// Edits and keys take effect only after this many later ones: WhatsApp.
    case appliesLate(Int)
    /// A selected suggestion follows the caret: address bars, Excel, Spotlight.
    case inlineSuggestion([String])
    /// The first text in a cell is lost unless a real key came first: Google Sheets in Safari.
    case firstKeyMustBeReal
    /// An insertion opens the cell but its text is lost. Marked text works: Excel.
    case cellEntersEditMode
    /// Moves the text elsewhere and keeps a placeholder with this selection: Google Docs.
    case takesTextAway(NSRange)
    /// Keeps an empty hidden field: VS Code terminal.
    case hiddenTerminalField
    /// Positions count from a place that changes between keys: Cursor.
    case renumbersPositions
    /// The key that ended a marked word is lost: Ghostty and Warp.
    case swallowsKeyAfterCommit
    case backspaceNotForwarded
    /// Replaces a word when Space follows it.
    case autocorrects([String: String])
    /// Return empties the field, as in a chat.
    case returnSendsMessage
    /// The field goes away and comes back right after a replacement: WebKit.
    case deactivatesAfterEdit(TimeInterval)
    case nilAnswers
    case wrongLengthAnswers
    /// Every question takes this long.
    case slow(TimeInterval)

    var testDescription: String { "\(self)" }
}
