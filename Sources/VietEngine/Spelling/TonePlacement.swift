/// Where the tone is drawn (spec 5.8). Computed on every render, so the tone moves by itself.
enum TonePlacement {
    /// The vowels that can carry the tone: without the `u` of `qu` and the `i` of `gi` before a vowel.
    /// nil if the word cannot take a tone.
    static func nucleus(of letters: [Letter]) -> ClosedRange<Int>? {
        guard var start = letters.firstIndex(where: \.isVowel) else { return nil }
        if start == 1 {
            let onset = letters[0].base, glide = letters[1].base
            let vowelFollows = letters.count > 2 && letters[2].isVowel
            if (onset == .q && glide == .u) || (onset == .g && glide == .i && vowelFollows) { start = 2 }
        }
        guard start < letters.count, letters[start].isVowel else { return nil }
        var end = start
        while end + 1 < letters.count, letters[end + 1].isVowel { end += 1 }
        return start...end
    }

    static func index(in letters: [Letter], style: ToneStyle) -> Int? {
        guard let nucleus = nucleus(of: letters) else { return nil }
        if let strong = nucleus.last(where: { takesToneFirst(letters[$0]) }) { return strong }
        if let horned = nucleus.first(where: { letters[$0].mark == .horn }) { return horned }

        let first = nucleus.lowerBound, second = first + 1
        switch nucleus.count {
        case 1: return first
        case 2 where nucleus.upperBound + 1 == letters.count:
            return style == .modern && isGlidePair(letters[first].base, letters[second].base) ? second : first
        default: return second
        }
    }

    /// ă â ê ô ơ
    private static func takesToneFirst(_ letter: Letter) -> Bool {
        switch letter.mark {
        case .circumflex, .breve: true
        case .horn: letter.base == .o
        case .none, .stroke: false
        }
    }

    private static func isGlidePair(_ first: Key, _ second: Key) -> Bool {
        switch (first, second) {
        case (.o, .a), (.o, .e), (.u, .y): true
        default: false
        }
    }
}
