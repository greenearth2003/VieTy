import Foundation
@testable import TypingCore

/// An app that holds a document and reports it, rightly or wrongly.
final class FakeTextClient: TextClient {
    let bundleID: String?
    let environment: FakeEnvironment
    let faults: Set<Fault>
    private(set) var document: FakeDocument
    private var report: (text: [UInt16], selection: NSRange)
    /// nil as text: the page answers with whatever it holds then.
    private var answers: [(due: TimeInterval, state: (text: [UInt16], selection: NSRange)?)] = []
    private var waiting: [(since: TimeInterval, change: () -> Void)] = []
    private var isEditingCell = false
    private var justCommitted = false
    private var numberingStart = 0

    /// No fake is slower than this, like the apps that were measured.
    private static let longestDelay: TimeInterval = 0.9

    /// Set by the typist: the word a key belongs to, and the words a key may change.
    var currentWord = 0
    var changeableWords: Set<Int> = [0]
    /// Text that was changed although it was neither the current word nor a suggestion.
    private(set) var violations: [String] = []

    private(set) var writes = 0
    private(set) var reads = 0
    private(set) var rangedWrites = 0
    private(set) var longestRead = 0
    var hasMarkedText: Bool { document.marked != nil }
    var text: String { document.text }

    init(before: String = "", after: String = "", bundleID: String? = "org.example.unknown",
         faults: Set<Fault> = [], environment: FakeEnvironment) {
        self.bundleID = bundleID
        self.faults = faults
        self.environment = environment
        document = FakeDocument(before: before, after: after)
        report = (Array((before + after).utf16), document.selection)
    }

    var reportsLate: Bool {
        faults.contains {
            switch $0 {
            case .chromiumCache, .chromiumAnswersOneByOne, .staleUntilPlainKey, .appliesLate: true
            default: false
            }
        }
    }

    // MARK: TextClient

    var supportsDocumentAccess: Bool {
        answerSlowly()
        return !faults.contains(.noDocumentAccess)
    }

    func selection() -> NSRange? {
        answerSlowly()
        if faults.contains(.noDocumentAccess) || faults.contains(.nilAnswers) { return nil }
        if faults.contains(.zeroCaretNoText) || faults.contains(.hiddenTerminalField) { return NSRange(location: 0, length: 0) }
        if let placeholder { return placeholder }
        receiveAnswers()
        return NSRange(location: report.selection.location - numberingStart, length: report.selection.length)
    }

    func text(in range: NSRange) -> String? {
        answerSlowly()
        longestRead = max(longestRead, range.length)
        if !faults.isDisjoint(with: [.noDocumentAccess, .nilAnswers, .zeroCaretNoText, .hiddenTerminalField]) { return nil }
        if placeholder != nil { return range == NSRange(location: 0, length: 1) ? "\u{200B}" : nil }
        receiveAnswers()
        let start = range.location + numberingStart
        guard range.location >= 0, start + range.length <= report.text.count else { return nil }
        let text = String(decoding: report.text[start..<start + range.length], as: UTF16.self)
        return faults.contains(.wrongLengthAnswers) ? text + "x" : text
    }

    func insert(_ text: String, replacing range: NSRange?) {
        writes += 1
        if range != nil { rangedWrites += 1 }
        let owner = FakeDocument.Owner.word(currentWord), changeable = changeableWords, start = numberingStart
        let range = range.map { NSRange(location: $0.location + start, length: $0.length) }
        let endsMarkedText = hasMarkedText
        if !endsMarkedText, losesInsertion { return }
        justCommitted = endsMarkedText
        perform(isAtCaret: range == nil, isReplacement: range != nil, reportedAtOnce: text) { [self] in
            if let range, !faults.contains(.ignoresRanges), placeholder == nil {
                let removed = document.replace(range, with: text, owner: owner)
                check(removed, mayChange: changeable, writing: text)
            } else {
                _ = document.insertAtCaret(text, owner: owner)
            }
            suggest()
        }
    }

    func setMarked(_ text: String) {
        writes += 1
        isEditingCell = true
        let owner = FakeDocument.Owner.word(currentWord)
        perform(isAtCaret: false) { [self] in document.setMarked(text, owner: owner) }
    }

    // MARK: Keys and events that reach the app

    /// The real key, after the input method returned it.
    func receive(_ key: TestKey) {
        if faults.contains(.swallowsKeyAfterCommit), justCommitted {
            justCommitted = false
            return
        }
        justCommitted = false
        let owner = FakeDocument.Owner.word(currentWord)
        if case .character(let character) = key {
            isEditingCell = true
            perform(isAtCaret: true, reportedAtOnce: String(character)) { [self] in
                if character == " " { autocorrect() }
                _ = document.insertAtCaret(String(character), owner: owner)
                suggest()
            }
        } else {
            perform(isAtCaret: false) { [self] in handle(key, owner: owner) }
        }
        if faults.contains(.staleUntilPlainKey) { showEverything() }
    }

    private func handle(_ key: TestKey, owner: FakeDocument.Owner) {
        switch key {
        case .backspace:
            if !faults.contains(.backspaceNotForwarded) { document.deleteBackward() }
        case .enter:
            if faults.contains(.returnSendsMessage) {
                document = FakeDocument()
            } else {
                _ = document.insertAtCaret("\n", owner: owner)
            }
        case .tab: _ = document.insertAtCaret("\t", owner: owner)
        case .left: moveCaret(to: document.selection.location - (document.selection.length > 0 ? 0 : 1))
        case .right:
            document.acceptSuggestion()
            moveCaret(to: document.selection.location + max(1, document.selection.length))
        case .down: moveCaret(to: document.units.count)
        case .escape: if document.selection.length > 0, isSuggesting { document.replace(document.selection, with: "", owner: owner) }
        case .selectAll: document.selection = NSRange(location: 0, length: document.units.count)
        case .paste: _ = document.insertAtCaret("dán as", owner: .foreign)
        case .character, .copy, .undo, .wordBackspace, .flip, .toggle: break
        }
    }

    private func moveCaret(to position: Int) {
        document.selection = NSRange(location: min(max(0, position), document.units.count), length: 0)
    }

    /// A click or a script, without any key.
    func placeCaret(at position: Int) {
        perform(isAtCaret: false) { [self] in moveCaret(to: position) }
    }

    /// Another person or a script edits the text. The caret stays with the text it was in.
    func insertBehindOurBack(_ text: String, at position: Int) {
        perform(isAtCaret: false) { [self] in
            let selection = document.selection
            document.replace(NSRange(location: position, length: 0), with: text, owner: .foreign)
            let shift = position <= selection.location ? text.utf16.count : 0
            document.selection = NSRange(location: selection.location + shift, length: selection.length)
        }
    }

    /// Everything that is still on its way arrives.
    func settle() {
        applyWaiting(atMost: 0)
        showEverything()
    }

    private func applyWaiting(atMost count: Int) {
        guard !waiting.isEmpty else { return }
        while let first = waiting.first, waiting.count > count || environment.now - first.since > Self.longestDelay {
            waiting.removeFirst().change()
        }
        showEverything()
    }

    /// Called before each key.
    func prepareForKey(renumberedBy step: Int) {
        guard faults.contains(.renumbersPositions) else { return }
        let caret = document.selection.location
        let wordLength = document.units[..<caret].reversed().prefix { $0.owner == .word(currentWord) }.count
        numberingStart = max(0, caret - wordLength - 2 - step)
    }

    // MARK: What the app does with a change

    private func perform(isAtCaret: Bool, isReplacement: Bool = false, reportedAtOnce text: String? = nil, _ change: @escaping () -> Void) {
        if let count = faults.compactMap({ if case .appliesLate(let count) = $0 { count } else { nil } }).first {
            waiting.append((environment.now, change))
            applyWaiting(atMost: count)
            return
        }
        receiveAnswers()
        change()
        if let delay = faults.compactMap({ if case .chromiumCache(let delay) = $0 { delay } else { nil } }).first {
            if answers.isEmpty { answers = [(environment.now + delay, nil)] }
        } else if let delay = faults.compactMap({ if case .chromiumAnswersOneByOne(let delay) = $0 { delay } else { nil } }).first {
            answers.append((environment.now + delay, current))
        } else if !faults.contains(.staleUntilPlainKey) || !isReplacement {
            showEverything()
            return
        }
        if isAtCaret, let text {
            let units = Array(text.utf16), selection = report.selection
            report.text.replaceSubrange(selection.location..<selection.location + selection.length, with: units)
            report.selection = NSRange(location: selection.location + units.count, length: 0)
        }
    }

    private var current: (text: [UInt16], selection: NSRange) { (document.units.map(\.code), document.selection) }

    private func receiveAnswers() {
        applyWaiting(atMost: .max)
        while let next = answers.first, next.due <= environment.now {
            report = next.state ?? current
            answers.removeFirst()
        }
    }

    private func showEverything() {
        answers = []
        report = current
    }

    private func check(_ removed: [FakeDocument.Unit], mayChange words: Set<Int>, writing text: String) {
        let wrong = removed.filter {
            if case .word(let word) = $0.owner { !words.contains(word) } else { $0.owner != .suggestion }
        }
        if !wrong.isEmpty {
            violations.append("\(String(decoding: removed.map(\.code), as: UTF16.self)) became \(text)")
        }
    }

    private var placeholder: NSRange? {
        faults.compactMap { if case .takesTextAway(let range) = $0 { range } else { nil } }.first
    }

    private var losesInsertion: Bool {
        guard !isEditingCell, faults.contains(.firstKeyMustBeReal) || faults.contains(.cellEntersEditMode) else { return false }
        isEditingCell = true
        return true
    }

    private var isSuggesting: Bool { document.units.contains { $0.owner == .suggestion } }

    private func suggest() {
        let words: [String] = faults.flatMap { fault -> [String] in if case .inlineSuggestion(let words) = fault { words } else { [] } }
        let caret = document.selection.location
        guard !words.isEmpty, document.selection.length == 0, caret == document.units.count else { return }
        let typed = document.text.split(separator: " ", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        guard !typed.isEmpty, let word = words.first(where: { $0.hasPrefix(typed) && $0 != typed }) else { return }
        document.suggest(String(word.dropFirst(typed.count)))
    }

    private func autocorrect() {
        for case .autocorrects(let corrections) in faults {
            let caret = document.selection.location
            for (wrong, right) in corrections {
                let length = wrong.utf16.count
                guard document.selection.length == 0, caret >= length,
                      String(decoding: document.units[(caret - length)..<caret].map(\.code), as: UTF16.self) == wrong else { continue }
                document.replace(NSRange(location: caret - length, length: length), with: right, owner: .foreign)
                return
            }
        }
    }

    private func answerSlowly() {
        reads += 1
        for case .slow(let duration) in faults { environment.now += duration }
    }
}
