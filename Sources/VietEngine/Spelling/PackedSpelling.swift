/// A toneless lower-case spelling packed at 5 bits a letter, so lookups hash one integer.
struct PackedSpelling: Hashable, Sendable {
    private(set) var bits: UInt64 = 0

    private static let maxLetters = 12

    private init() {}

    /// nil if the letters cannot occur in any table.
    init?(_ letters: some Collection<Letter>) {
        guard letters.count <= Self.maxLetters else { return nil }
        for letter in letters {
            guard let code = Self.code(base: letter.base, mark: letter.mark) else { return nil }
            bits = bits << 5 | code
        }
    }

    /// f, j and w never occur in a syllable. Their codes are used for marked letters.
    private static func code(base: Key, mark: Mark) -> UInt64? {
        switch (base, mark) {
        case (.a, .breve): 6
        case (.a, .circumflex): 10
        case (.e, .circumflex): 23
        case (.o, .circumflex): 27
        case (.o, .horn): 28
        case (.u, .horn): 29
        case (.d, .stroke): 30
        case (UInt8(ascii: "f"), _), (UInt8(ascii: "j"), _), (.w, _): nil
        case (_, .none) where base.isLower: UInt64(base - .a) + 1
        default: nil
        }
    }

    /// Every prefix of the syllable, with every subset of its marked letters replaced by plain ones.
    static func prefixVariants(of syllable: String) -> [PackedSpelling] {
        var result: [PackedSpelling] = [], current = [PackedSpelling()]
        for character in syllable {
            let (base, mark) = split(character)
            let codes = Set([code(base: base, mark: mark)!, code(base: base, mark: .none)!])
            current = current.flatMap { spelling in
                codes.map { code in
                    var longer = spelling
                    longer.bits = longer.bits << 5 | code
                    return longer
                }
            }
            result += current
        }
        return result
    }

    init(syllable: String) {
        for character in syllable {
            let (base, mark) = Self.split(character)
            bits = bits << 5 | Self.code(base: base, mark: mark)!
        }
    }

    private static func split(_ character: Character) -> (base: Key, mark: Mark) {
        switch character {
        case "ă": (.a, .breve)
        case "â": (.a, .circumflex)
        case "ê": (.e, .circumflex)
        case "ô": (.o, .circumflex)
        case "ơ": (.o, .horn)
        case "ư": (.u, .horn)
        case "đ": (.d, .stroke)
        default: (character.asciiValue!, .none)
        }
    }
}
