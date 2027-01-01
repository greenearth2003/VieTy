/// Keys are kept as ASCII bytes: only letters and digits can be part of a word.
typealias Key = UInt8

extension Key {
    var isDigit: Bool { self >= UInt8(ascii: "0") && self <= UInt8(ascii: "9") }
    var isUpper: Bool { self >= UInt8(ascii: "A") && self <= UInt8(ascii: "Z") }
    var isLower: Bool { self >= UInt8(ascii: "a") && self <= UInt8(ascii: "z") }
    var lowered: Key { isUpper ? self | 0x20 : self }

    /// nil if the character can never belong to a word.
    init?(_ character: Character) {
        guard let value = character.asciiValue, value.isDigit || value.isUpper || value.isLower else { return nil }
        self = value
    }

    static let a = UInt8(ascii: "a"), c = UInt8(ascii: "c"), d = UInt8(ascii: "d"), e = UInt8(ascii: "e")
    static let g = UInt8(ascii: "g"), h = UInt8(ascii: "h"), i = UInt8(ascii: "i"), k = UInt8(ascii: "k")
    static let o = UInt8(ascii: "o"), p = UInt8(ascii: "p"), q = UInt8(ascii: "q"), t = UInt8(ascii: "t")
    static let u = UInt8(ascii: "u"), w = UInt8(ascii: "w"), y = UInt8(ascii: "y")
}

extension String {
    init(keys: some Sequence<Key>) {
        var text = ""
        for key in keys { text.unicodeScalars.append(Unicode.Scalar(key)) }
        self = text
    }
}
