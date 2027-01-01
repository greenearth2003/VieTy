import Foundation
@testable import VietEngine

/// A syllable of spec 12.4 with one of the tones it may take, and the keys that type it.
/// Uses Unicode decomposition, so it checks the engine's tables independently.
struct TonedSyllable {
    static let toneMarks: [Unicode.Scalar?] = [nil, "\u{301}", "\u{300}", "\u{309}", "\u{303}", "\u{323}"]
    private static let telexTones = ["", "s", "f", "r", "x", "j"]
    private static let vniTones = ["", "1", "2", "3", "4", "5"]
    private static let telexMarks: [Character: String] =
        ["ă": "aw", "â": "aa", "ê": "ee", "ô": "oo", "ơ": "ow", "ư": "uw", "đ": "dd"]
    private static let vniMarks: [Character: String] =
        ["ă": "a8", "â": "a6", "ê": "e6", "ô": "o6", "ơ": "o7", "ư": "u7", "đ": "d9"]

    let toneless: String
    let tone: Int

    static func all(informalOnsets: Bool = false) -> [TonedSyllable] {
        SyllableTables.syllables(informalOnsets: informalOnsets).sorted().flatMap { syllable in
            allowedTones(syllable).map { TonedSyllable(toneless: syllable, tone: $0) }
        }
    }

    private static func allowedTones(_ syllable: String) -> [Int] {
        if syllable.hasSuffix("k") { return [0, 1, 5] }
        let isStopped = ["p", "t", "c", "ch"].contains { syllable.hasSuffix($0) }
        return isStopped ? [1, 5] : Array(0...5)
    }

    /// Telex types ô for `oo`, so these need a third `o` (spec 6.6).
    var hasPlainDoubleO: Bool { toneless.contains("oo") }

    /// Marks next to their letters, tone key last.
    func keys(_ method: TypingMethod) -> String {
        letterKeys(method).joined() + toneKey(method)
    }

    /// Marks next to their letters, tone key after the last vowel.
    func keysWithToneAfterVowel(_ method: TypingMethod) -> String {
        var keys = letterKeys(method)
        let lastVowel = toneless.lastIndex { "aăâeêioôơuưy".contains($0) }!
        keys.insert(toneKey(method), at: toneless.distance(from: toneless.startIndex, to: lastVowel) + 1)
        return keys.joined()
    }

    private func letterKeys(_ method: TypingMethod) -> [String] {
        let marks = method == .vni ? Self.vniMarks : Self.telexMarks
        return toneless.map { marks[$0] ?? String($0) }
    }

    private func toneKey(_ method: TypingMethod) -> String {
        method == .vni ? Self.vniTones[tone] : Self.telexTones[tone]
    }

    /// Same letters and same tone. Which letter carries the tone is checked by the vectors.
    func matches(_ text: String) -> Bool {
        var found: [Unicode.Scalar] = [], rest = String.UnicodeScalarView()
        for scalar in text.decomposedStringWithCanonicalMapping.unicodeScalars {
            if Self.toneMarks.contains(scalar) { found.append(scalar) } else { rest.append(scalar) }
        }
        let expected = Self.toneMarks[tone].map { [$0] } ?? []
        return found == expected && String(rest).precomposedStringWithCanonicalMapping == toneless
    }

    /// The letters without any mark.
    static func baseLetters(_ text: String) -> String {
        String(text.decomposedStringWithCanonicalMapping.unicodeScalars.filter { $0.value < 0x80 || $0 == "đ" })
            .replacingOccurrences(of: "đ", with: "d")
    }
}
