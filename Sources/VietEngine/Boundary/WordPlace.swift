/// What stands directly before a word, as far as the engine saw it being typed (spec section 8.3).
struct WordPlace: Sendable, Hashable {
    private enum Token { case text, path, link }

    /// Lasts until the next space or line end.
    private var token = Token.text
    /// What was typed since the last word or space.
    private var separators = ""
    private var followsWord = false
    /// The text of the word before, if exactly one space is in between.
    private(set) var previousWord: String?

    /// `://` came before, so this is part of an address.
    var isInLink: Bool { token == .link }
    var isAfterDigit: Bool { separators.last.map(JoiningCharacters.isDigit) ?? false }
    /// The word continues a name: `user_`, `name@`.
    var isInIdentifier: Bool { separators.last == "_" || separators.last == "@" }

    /// The word is probably code, which also covers the dot in `config.max`.
    var isJoined: Bool {
        if token != .text || (followsWord && separators == ".") { return true }
        return separators.last.map(JoiningCharacters.joinsPreviousWord) ?? false
    }

    /// A character that belongs to no word was typed. `word` is the text that it ended, if any.
    mutating func append(_ character: Character, after word: String?) {
        if character.isWhitespace {
            self = WordPlace()
            previousWord = character == " " ? word : nil
            return
        }
        previousWord = nil
        if word != nil {
            followsWord = true
            separators = ""
        }
        // Only up to three characters are ever compared.
        separators = String((separators + String(character)).suffix(4))
        if followsWord, separators == "://" {
            token = .link
        } else if token == .text, !followsWord, ["/", "~/", "./", "../"].contains(separators) {
            token = .path
        }
    }
}
