/// The `uo` pair, whose horns depend on what surrounds it (spec 5.4): `thuở` but `thương`, `dươ`.
enum HornPair {
    /// Index of the `u`, ignoring the `u` of `qu`.
    static func index(in letters: [Letter]) -> Int? {
        letters.indices.dropLast().first { index in
            letters[index].base == .u && letters[index + 1].base == .o
                && !(index > 0 && letters[index - 1].base == .q)
        }
    }

    /// Both vowels already have the horns they should have.
    static func isFinished(_ letters: [Letter], at index: Int) -> Bool {
        letters[index + 1].mark == .horn && (letters[index].mark == .horn || keepsPlainU(letters, at: index))
    }

    static func normalised(_ letters: [Letter]) -> [Letter] {
        guard let index = index(in: letters) else { return letters }
        let u = letters[index].mark, o = letters[index + 1].mark
        guard o != .circumflex, u == .horn || o == .horn else { return letters }

        var result = letters
        if index + 2 < letters.count {
            result[index].mark = .horn
            result[index + 1].mark = .horn
        } else if o == .horn {
            result[index].mark = keepsPlainU(letters, at: index) ? .none : .horn
        }
        return result
    }

    /// Open `uơ` without an onset or after h, th, kh: `huơ`, `thuở`, `khuơ`.
    private static func keepsPlainU(_ letters: [Letter], at index: Int) -> Bool {
        guard index + 2 == letters.count else { return false }
        switch index {
        case 0: return true
        case 1: return letters[0].base == .h
        case 2: return letters[1].base == .h && (letters[0].base == .t || letters[0].base == .k)
        default: return false
        }
    }
}
