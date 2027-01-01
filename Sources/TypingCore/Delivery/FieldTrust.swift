import Foundation

/// What one field has shown about itself since it was activated.
struct FieldTrust {
    private(set) var level = Trust.unknown
    /// Proof from an earlier activation, or a rule. One failed check is enough to ask for a new proof.
    private(set) var canUseMemory = true
    private(set) var failedProofs = 0
    private var failedChecks = 0
    private var placeholder: NSRange?
    var replacementCheck = ReplacementCheck.notYetReplaced

    private static let maximumFailedProofs = 4
    private static let maximumFailedChecks = 2

    mutating func prove() {
        if level == .unknown { level = .proven }
    }

    mutating func refuse() { level = .refused }

    /// The text before the caret could not be read.
    mutating func countFailedProof() {
        level = .unknown
        failedProofs += 1
        if failedProofs >= Self.maximumFailedProofs { refuse() }
    }

    mutating func countMatch() { failedChecks = 0 }

    /// The text before the caret was not ours. Twice in a row means that the field cannot be used this way.
    mutating func countFailedCheck() {
        guard level != .refused else { return }
        canUseMemory = false
        level = .unknown
        failedChecks += 1
        if failedChecks >= Self.maximumFailedChecks { refuse() }
    }

    /// Google Docs is reported to answer {0,1} or {1,0} around a placeholder, whatever was typed.
    /// Returns false if the answer is suspicious. The same one at the next word settles it.
    mutating func acceptsSelection(_ selection: NSRange, characterBefore: String?) -> Bool {
        let isSuspicious = selection == NSRange(location: 0, length: 1)
            || (selection == NSRange(location: 1, length: 0) && characterBefore.map(Self.isPlaceholder) ?? true)
        guard isSuspicious else {
            placeholder = nil
            return true
        }
        if placeholder == selection { refuse() }
        placeholder = selection
        return false
    }

    private static func isPlaceholder(_ text: String) -> Bool {
        guard let scalar = text.unicodeScalars.first else { return true }
        switch scalar.value {
        case 0xA0, 0x200B...0x200D, 0x2060, 0xFEFF, 0xFFFC: return true
        default: return false
        }
    }
}

/// Reading correctly does not prove that an app honours a replacement range, so the first replacement is looked at.
enum ReplacementCheck {
    case notYetReplaced
    /// `ifIgnored` is the text before the caret in an app that inserts without removing the old letters.
    case waiting(since: TimeInterval, ifIgnored: String)
    case passed

    var isWaiting: Bool {
        if case .waiting = self { return true }
        return false
    }

    mutating func append(_ text: String) {
        if case .waiting(let since, let ignored) = self { self = .waiting(since: since, ifIgnored: ignored + text) }
    }

    mutating func deleteLast() {
        if case .waiting(let since, let ignored) = self {
            self = .waiting(since: since, ifIgnored: String(ignored.dropLast()))
        }
    }

    /// The word ended before the app showed the result.
    mutating func giveUp() { if isWaiting { self = .notYetReplaced } }
}
