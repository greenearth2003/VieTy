import Foundation

/// The text an app really holds. Every unit knows which word it belongs to.
struct FakeDocument {
    struct Unit: Equatable {
        var code: UInt16
        var owner: Owner
    }

    enum Owner: Equatable {
        /// Was there before, was pasted, or was written by the app.
        case foreign
        case suggestion
        case word(Int)
    }

    private(set) var units: [Unit]
    var selection: NSRange
    private(set) var marked: NSRange?

    init(before: String = "", after: String = "") {
        units = (before + after).utf16.map { Unit(code: $0, owner: .foreign) }
        selection = NSRange(location: before.utf16.count, length: 0)
    }

    var text: String { String(decoding: units.map(\.code), as: UTF16.self) }
    var foreignText: String { String(decoding: units.filter { $0.owner == .foreign }.map(\.code), as: UTF16.self) }

    func text(ownedBy word: Int) -> String {
        String(decoding: units.filter { $0.owner == .word(word) }.map(\.code), as: UTF16.self)
    }

    func clamped(_ range: NSRange) -> NSRange {
        let start = min(max(0, range.location), units.count)
        return NSRange(location: start, length: min(max(0, range.length), units.count - start))
    }

    /// Returns what was removed. The caret goes behind the new text.
    @discardableResult
    mutating func replace(_ range: NSRange, with text: String, owner: Owner) -> [Unit] {
        let range = clamped(range)
        let removed = Array(units[range.location..<range.location + range.length])
        let added = text.utf16.map { Unit(code: $0, owner: owner) }
        units.replaceSubrange(range.location..<range.location + range.length, with: added)
        selection = NSRange(location: range.location + added.count, length: 0)
        marked = nil
        return removed
    }

    mutating func setMarked(_ text: String, owner: Owner) {
        let start = (marked ?? selection).location
        replace(marked ?? selection, with: text, owner: owner)
        marked = text.isEmpty ? nil : NSRange(location: start, length: text.utf16.count)
    }

    mutating func insertAtCaret(_ text: String, owner: Owner) -> [Unit] {
        replace(marked ?? selection, with: text, owner: owner)
    }

    mutating func suggest(_ rest: String) {
        let caret = selection.location
        replace(NSRange(location: caret, length: 0), with: rest, owner: .suggestion)
        selection = NSRange(location: caret, length: rest.utf16.count)
    }

    mutating func acceptSuggestion() {
        for index in units.indices where units[index].owner == .suggestion { units[index].owner = .foreign }
    }

    mutating func deleteBackward() {
        if selection.length > 0 {
            replace(selection, with: "", owner: .foreign)
        } else if selection.location > 0 {
            let length = String(decoding: units[..<selection.location].map(\.code), as: UTF16.self)
                .last.map { String($0).utf16.count } ?? 1
            replace(NSRange(location: selection.location - length, length: length), with: "", owner: .foreign)
        }
    }
}
