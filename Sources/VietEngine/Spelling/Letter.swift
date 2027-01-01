enum Mark: UInt8, Sendable { case none, circumflex, horn, breve, stroke }

/// The raw value is the column in `VowelTable`.
enum Tone: Int, Sendable { case none, acute, grave, hook, tilde, dot }

/// One displayed character, without its tone.
struct Letter: Sendable {
    /// Lower-case ASCII.
    var base: Key
    var mark: Mark = .none
    var isUpper = false
    /// Indexes into the keys of the word: the base key first, then the mark keys.
    var sources: [Int]

    var isVowel: Bool {
        switch base {
        case .a, .e, .i, .o, .u, .y: true
        default: false
        }
    }

    /// Also forgets the keys that made the mark.
    mutating func removeMark() {
        mark = .none
        sources = [sources[0]]
    }

    func scalar(tone: Tone = .none) -> Unicode.Scalar {
        if let row = VowelTable.row(base: base, mark: mark) {
            return VowelTable.scalar(row: row, tone: tone, isUpper: isUpper)
        }
        if mark == .stroke { return isUpper ? "Đ" : "đ" }
        return Unicode.Scalar(isUpper ? base & ~0x20 : base)
    }
}

/// The 12 vowels by 6 tones, so nothing is normalised at run time.
enum VowelTable {
    static func row(base: Key, mark: Mark) -> Int? {
        switch (base, mark) {
        case (.a, .none): 0
        case (.a, .breve): 1
        case (.a, .circumflex): 2
        case (.e, .none): 3
        case (.e, .circumflex): 4
        case (.i, .none): 5
        case (.o, .none): 6
        case (.o, .circumflex): 7
        case (.o, .horn): 8
        case (.u, .none): 9
        case (.u, .horn): 10
        case (.y, .none): 11
        default: nil
        }
    }

    static func scalar(row: Int, tone: Tone, isUpper: Bool) -> Unicode.Scalar {
        (isUpper ? upper : lower)[row * 6 + tone.rawValue]
    }

    private static let lower = Array(
        "aáàảãạăắằẳẵặâấầẩẫậeéèẻẽẹêếềểễệiíìỉĩịoóòỏõọôốồổỗộơớờởỡợuúùủũụưứừửữựyýỳỷỹỵ".unicodeScalars)
    private static let upper = Array(
        "AÁÀẢÃẠĂẮẰẲẴẶÂẤẦẨẪẬEÉÈẺẼẸÊẾỀỂỄỆIÍÌỈĨỊOÓÒỎÕỌÔỐỒỔỖỘƠỚỜỞỠỢUÚÙỦŨỤƯỨỪỬỮỰYÝỲỶỸỴ".unicodeScalars)
}
