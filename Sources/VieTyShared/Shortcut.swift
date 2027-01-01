/// A key with modifiers, judged by its position on the keyboard, as macOS judges its own shortcuts.
public struct Shortcut: Sendable, Hashable {
    /// The bits are those of NSEvent.ModifierFlags.
    public struct Modifiers: OptionSet, Sendable, Hashable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }

        public static let shift = Modifiers(rawValue: 1 << 17)
        public static let control = Modifiers(rawValue: 1 << 18)
        public static let option = Modifiers(rawValue: 1 << 19)
        public static let command = Modifiers(rawValue: 1 << 20)
        static let all: Modifiers = [.shift, .control, .option, .command]
    }

    public let keyCode: UInt16
    public let modifiers: Modifiers

    public init(keyCode: UInt16, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(.all)
    }

    /// Takes `NSEvent.keyCode` and `NSEvent.modifierFlags.rawValue`. Caps Lock and similar flags are ignored.
    public init(keyCode: UInt16, eventFlags: UInt) {
        self.init(keyCode: keyCode, modifiers: Modifiers(rawValue: eventFlags))
    }

    public static let defaultToggle = Shortcut(keyCode: 49, modifiers: [.control, .shift])
    public static let defaultFlip = Shortcut(keyCode: 6, modifiers: [.control, .shift])

    /// Control plus one more modifier. Control alone belongs to terminal programs, Option and Shift type
    /// characters, and apps may take Command shortcuts before an input method sees them.
    public var isAllowed: Bool {
        modifiers.contains(.control) && modifiers != .control && Self.keyNames[keyCode] != nil
    }
}

// MARK: - Names

extension Shortcut {
    /// As menus show it: `⌃⇧Space`.
    public var symbols: String {
        Self.modifierNames.reduce("") { modifiers.contains($1.flag) ? $0 + $1.symbol : $0 } + keyName
    }

    /// For VoiceOver: `Control Shift Space`.
    public var spokenName: String {
        (Self.modifierNames.filter { modifiers.contains($0.flag) }.map(\.name) + [keyName]).joined(separator: " ")
    }

    private var keyName: String { Self.keyNames[keyCode] ?? "#\(keyCode)" }

    /// In the order Apple uses. The lower-case names are also the stored form.
    static let modifierNames: [(flag: Modifiers, symbol: String, name: String)] = [
        (.control, "⌃", "Control"), (.option, "⌥", "Option"), (.shift, "⇧", "Shift"), (.command, "⌘", "Command"),
    ]

    /// Virtual key codes with their US names. Escape, Delete and Tab are left out: dialogs need them.
    private static let keyNames: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B", 12: "Q",
        13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 31: "O", 32: "U", 34: "I", 35: "P", 37: "L", 38: "J",
        40: "K", 45: "N", 46: "M",
        18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
        24: "=", 27: "-", 30: "]", 33: "[", 39: "'", 41: ";", 42: "\\", 43: ",", 44: "/", 47: ".", 50: "`",
        49: "Space", 36: "Return", 123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9",
        109: "F10", 103: "F11", 111: "F12",
    ]
}
