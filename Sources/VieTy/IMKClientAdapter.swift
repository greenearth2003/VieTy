import AppKit
import Carbon
import InputMethodKit
import TypingCore

/// The only type that talks to the text field. Made for one callback and not kept.
final class IMKClientAdapter: TextClient {
    typealias Client = any IMKTextInput & NSObjectProtocol

    private static let nowhere = NSRange(location: NSNotFound, length: NSNotFound)
    private let client: Client

    init(_ client: Client) { self.client = client }

    /// IMK hands over clients as Any. nil if there is none, and then the key belongs to the app.
    convenience init?(sender: Any?, controller: IMKInputController) {
        guard let client = sender as? Client ?? controller.client() else { return nil }
        self.init(client)
    }

    private(set) lazy var bundleID: String? = client.bundleIdentifier()

    var supportsDocumentAccess: Bool {
        client.supportsProperty(TSMDocumentPropertyTag(kTSMDocumentSupportDocumentAccessPropertyTag))
    }

    func selection() -> NSRange? {
        let range = client.selectedRange()
        return range.location == NSNotFound ? nil : range
    }

    func text(in range: NSRange) -> String? {
        guard let text = client.attributedSubstring(from: range)?.string, text.utf16.count == range.length else { return nil }
        return text
    }

    func insert(_ text: String, replacing range: NSRange?) {
        client.insertText(text, replacementRange: range ?? Self.nowhere)
    }

    func setMarked(_ text: String) {
        let marked = NSAttributedString(string: text, attributes: [
            .underlineStyle: NSUnderlineStyle.single.rawValue, .markedClauseSegment: 0,
        ])
        client.setMarkedText(marked, selectionRange: NSRange(location: text.utf16.count, length: 0),
                             replacementRange: Self.nowhere)
    }
}
