/// The bits are those of NSEvent.ModifierFlags, so the input method can pass its raw value.
public struct KeyModifiers: OptionSet, Sendable, Hashable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    public static let shift = KeyModifiers(rawValue: 1 << 17)
    public static let control = KeyModifiers(rawValue: 1 << 18)
    public static let option = KeyModifiers(rawValue: 1 << 19)
    public static let command = KeyModifiers(rawValue: 1 << 20)
    /// Set for the numeric keypad, and also for the arrow keys.
    public static let numericPad = KeyModifiers(rawValue: 1 << 21)

    static let all: KeyModifiers = [.shift, .control, .option, .command]
}

/// One key press, with the values of an NSEvent of type keyDown.
public struct KeyInput: Sendable, Hashable {
    public var keyCode: UInt16
    public var characters: String
    public var modifiers: KeyModifiers
    public var isRepeat: Bool

    public init(keyCode: UInt16, characters: String?, modifiers: KeyModifiers = [], isRepeat: Bool = false) {
        self.keyCode = keyCode
        self.characters = characters ?? ""
        self.modifiers = modifiers
        self.isRepeat = isRepeat
    }
}

/// What the input method must tell macOS about the key.
public enum KeyDisposition: Sendable, Hashable {
    /// The app must not see the key.
    case handled
    /// The app receives the real key.
    case returnedToApp
}

/// A shortcut, judged by key position as macOS judges its own.
public struct KeyCombination: Sendable, Hashable {
    public var keyCode: UInt16
    public var modifiers: KeyModifiers

    public init(keyCode: UInt16, modifiers: KeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(.all)
    }

    public static let controlShiftSpace = KeyCombination(keyCode: 49, modifiers: [.control, .shift])
    public static let controlShiftZ = KeyCombination(keyCode: 6, modifiers: [.control, .shift])

    func matches(_ key: KeyInput) -> Bool {
        key.keyCode == keyCode && key.modifiers.intersection(.all) == modifiers
    }
}
