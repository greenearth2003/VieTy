import Foundation
@testable import TypingCore

/// Random keys with the habits that cause trouble: short words that look alike, Backspace, marks typed late.
struct RandomKeys {
    var generator: SeededGenerator
    private var rest: [TestKey] = []

    private static let words = [
        "a", "an", "as", "af", "aa", "la", "laf", "las", "dd", "dda", "ddi", "o", "oo", "w", "tieengs", "vieetj", "nguyeenx",
        "khoong", "khoongs", "dduowngf", "dduwowcj", "hoaf", "hoafn", "quyeenr", "giuwowngf", "thuowng", "user", "data",
        "office", "this", "windows", "docs", "class", "Nam", "VIEETJ", "Ddi",
    ]

    init(seed: UInt64) { generator = SeededGenerator(seed: seed) }

    mutating func next() -> TestKey {
        if generator.chance(7) { return .backspace }
        if rest.isEmpty {
            if generator.chance(25) {
                let length = Int.random(in: 1...5, using: &generator)
                rest = (0..<length).map { _ in .character("aaeoowsfjdnghiu".randomElement(using: &generator)!) }
            } else {
                rest = Self.words.randomElement(using: &generator)!.map { .character($0) }
            }
            rest.append(.character(generator.chance(85) ? " " : ".,-(1_".randomElement(using: &generator)!))
        }
        return rest.removeFirst()
    }
}

/// Repeats `session` with a new seed each time. The seed is in the failure text.
func forEachSeed(_ count: Int, _ session: (UInt64) -> Void) {
    let first = UInt64.random(in: 0...UInt64.max / 2)
    for index in 0..<UInt64(scaled(count)) { session(first + index) }
}
