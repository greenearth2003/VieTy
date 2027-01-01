import Foundation

/// A word written without marked text, and everything the app could be showing for it.
struct DirectWord {
    /// What the app shows once it has caught up.
    private(set) var shown: String
    /// Older texts that a slow app may still report (docs/architecture.md, section 4.5).
    private(set) var olderViews: [String] = []
    var check = Check.ifChanged

    /// When the app's text must be compared before the next key is used.
    enum Check {
        /// Letters that are only added need no comparison.
        case ifChanged
        /// Anything can have happened during a pause.
        case afterPause
        /// The word was left and is current again, so the character before it must not be a letter either.
        case withWordStart
    }

    private static let maximumOlderViews = 12

    init(_ text: String) { shown = text }

    var length: Int { shown.utf16.count }

    /// Written at the caret, which also shows up at once in an outdated report.
    mutating func append(_ text: String) {
        shown += text
        olderViews = olderViews.map { $0 + text }
    }

    mutating func replace(with text: String) {
        keepCurrentView()
        shown = text
    }

    /// The app deletes the last character by itself. Returns how many UTF-16 units that was.
    mutating func deleteLast() -> Int {
        guard !shown.isEmpty else { return 0 }
        keepCurrentView()
        return String(shown.removeLast()).utf16.count
    }

    private mutating func keepCurrentView() {
        olderViews.removeAll { $0 == shown }
        olderViews.append(shown)
        if olderViews.count > Self.maximumOlderViews { olderViews.removeFirst() }
    }

    enum Match { case current, older }

    /// Compares a text of the app with what it could be showing.
    func match(_ text: String) -> Match? {
        if TextComparison.isSame(text, shown) { return .current }
        return olderViews.contains { TextComparison.isSame(text, $0) } ? .older : nil
    }

    /// Whether the app could be showing a text of this length.
    func hasView(ofLength length: Int) -> Bool {
        self.length == length || olderViews.contains { $0.utf16.count == length }
    }
}

enum TextComparison {
    /// Exact code units, except that web pages show a typed space as a no-break space.
    static func isSame(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf16.elementsEqual(rhs.utf16) { $0 == $1 || (isSpace($0) && isSpace($1)) }
    }

    private static func isSpace(_ unit: UInt16) -> Bool { unit == 0x20 || unit == 0xA0 }
}

/// The smallest change at the end of a text, in UTF-16 units.
struct TextChange {
    var deletedLength: Int
    var inserted: String

    init(from old: String, to new: String) {
        let old = Array(old.utf16), new = Array(new.utf16)
        var common = zip(old, new).prefix { $0 == $1 }.count
        // Some apps ignore an empty insertion, so a pure deletion writes the letter before it again.
        if common == new.count, common < old.count, common > 0 { common -= 1 }
        deletedLength = old.count - common
        inserted = String(decoding: new[common...], as: UTF16.self)
    }
}
