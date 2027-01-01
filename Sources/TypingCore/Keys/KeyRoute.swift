import VietEngine

/// What a key means for the open word. Rows 3 to 10 of the table in docs/architecture.md, section 5.3.
enum KeyRoute: Equatable {
    /// Ends the word and leaves it: shortcuts, arrows, Escape, dead keys.
    case leave
    /// Ends the word without correcting it, because the app will delete or undo by itself.
    case abandon
    /// Return, Enter or Tab.
    case newPlace(Character)
    case backspace
    /// Ends the word and types a character.
    case boundary(Character)
    case type(Character, KeyOrigin)

    init(_ key: KeyInput) {
        let kind = Kind(key)
        if !key.modifiers.isDisjoint(with: [.command, .control]), kind != .newPlace("\n") {
            let isUndo = key.modifiers.contains(.command) && key.characters.lowercased() == "z"
            self = kind == .backspace || isUndo ? .abandon : .leave
            return
        }
        switch kind {
        case .navigation, .noCharacter: self = .leave
        case .newPlace(let character): self = .newPlace(character)
        case .backspace: self = key.modifiers.contains(.option) ? .abandon : .backspace
        case .character(let character):
            if key.modifiers.contains(.option) {
                // Some layouts type plain letters with Option. They are not Telex or VNI keys.
                self = character.isWordKey ? .leave : .boundary(character)
            } else {
                let isKeypad = key.modifiers.contains(.numericPad) && character.isNumber
                self = .type(character, isKeypad ? .keypad : key.isRepeat ? .autoRepeat : .press)
            }
        }
    }
}

private enum Kind: Equatable {
    case character(Character), newPlace(Character), backspace, navigation, noCharacter

    /// Key codes are used only for keys that type no character, so every layout works.
    init(_ key: KeyInput) {
        switch key.keyCode {
        case 36, 76: self = .newPlace("\n")
        case 48: self = .newPlace("\t")
        case 51: self = .backspace
        case 53, 114, 115, 116, 117, 119, 121, 123...126: self = .navigation
        default:
            guard let character = key.characters.first, key.characters.count == 1,
                  let scalar = character.unicodeScalars.first else { self = .noCharacter; return }
            switch scalar.value {
            case 0xF700...0xF8FF: self = .navigation
            case 0..<0x20, 0x7F: self = .noCharacter
            default: self = .character(character)
            }
        }
    }
}

extension Character {
    /// An ASCII letter or digit: the keys that a word can be made of.
    var isWordKey: Bool { isASCII && (isLetter || isNumber) }
}
