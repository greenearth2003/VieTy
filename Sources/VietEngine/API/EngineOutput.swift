/// Delete `deleteCount` characters immediately before the caret, then insert `insert`.
/// All engine text is NFC with one UTF-16 unit per character, so the count is also a UTF-16 length.
public struct TextEdit: Sendable, Hashable {
    public var deleteCount: Int
    public var insert: String

    public init(deleteCount: Int = 0, insert: String = "") {
        self.deleteCount = deleteCount
        self.insert = insert
    }

    public static let none = TextEdit()
    public var isEmpty: Bool { deleteCount == 0 && insert.isEmpty }
}

extension TextEdit {
    /// The smallest edit at the end of the text that turns `old` into `new`.
    init(from old: String, to new: String) {
        let oldScalars = old.unicodeScalars, newScalars = new.unicodeScalars
        var oldIndex = oldScalars.startIndex, newIndex = newScalars.startIndex
        while oldIndex < oldScalars.endIndex, newIndex < newScalars.endIndex,
              oldScalars[oldIndex] == newScalars[newIndex] {
            oldScalars.formIndex(after: &oldIndex)
            newScalars.formIndex(after: &newIndex)
        }
        self.init(deleteCount: oldScalars.distance(from: oldIndex, to: oldScalars.endIndex),
                  insert: String(newScalars[newIndex...]))
    }
}

/// Whether the app may see the key after the edit was applied.
public enum KeyAction: Sendable, Hashable { case consume, passThrough }

/// press: a real key press. autoRepeat: the system repeats a held key. keypad: the numeric keypad.
public enum KeyOrigin: Sendable, Hashable { case press, autoRepeat, keypad }

public struct CommittedWord: Sendable, Hashable {
    /// The raw keys, as typed.
    public var keys: String
    /// What is on screen now.
    public var text: String
    /// What the keys compose to.
    public var composed: String
    /// `text` is not the composition.
    public var restored: Bool
}

public struct EngineOutput: Sendable, Hashable {
    public var edit: TextEdit
    public var key: KeyAction
    public var committed: CommittedWord?

    public init(edit: TextEdit = .none, key: KeyAction, committed: CommittedWord? = nil) {
        self.edit = edit
        self.key = key
        self.committed = committed
    }
}

public struct Composition: Sendable, Hashable {
    public var text: String
    /// Complete as defined in spec 5.6, which also accepts abbreviations without a vowel.
    public var isLegalSyllable: Bool
    /// The word can no longer be Vietnamese and shows its raw keys.
    public var isLiteral: Bool
    /// A mark or tone was undone by repeating its key.
    public var hasUndo: Bool
}
