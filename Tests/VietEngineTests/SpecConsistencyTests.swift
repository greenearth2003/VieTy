import Foundation
import Testing
@testable import VietEngine

/// The specification is the authority, so copies of its data must not drift away from it.
@Suite struct SpecConsistencyTests {
    @Test func fixtureHoldsEveryRowOfTheSpecification() throws {
        let section = try Self.section("## 13. ", until: "## 14. ")
        let rows = section.split(separator: "\n").filter { $0.hasPrefix("| ") && $0.dropFirst(2).first!.isNumber }
        #expect(rows.count == SpecVector.all.count)
        for (row, vector) in zip(rows, SpecVector.all) {
            let cells = row.split(separator: " | ").map { $0.trimmingCharacters(in: ["`", "|", " "]) }
            #expect(cells[0] == String(vector.number))
            #expect(cells[1] == vector.keys)
            #expect(cells[4] == (vector.expected.isEmpty ? "(empty)" : vector.expected))
        }
    }

    @Test func lexiconHoldsTheListsOfTheSpecification() throws {
        let section = try Self.section("## 11. ", until: "## 12. ")
        let blocks = section.components(separatedBy: "```text\n").dropFirst()
            .map { CoreLexicon.words($0.components(separatedBy: "```")[0]) }
        let lists = [CoreLexiconWords.english, CoreLexiconWords.preferEnglish, CoreLexiconWords.preferVietnamese,
                     CoreLexiconWords.vietnamese, CoreLexiconWords.englishAfter, CoreLexiconWords.listedEnglish,
                     CoreLexiconWords.englishFunctionWords, CoreLexiconWords.plainVietnamese]
        #expect(lists.map(CoreLexicon.words) == blocks)
    }

    @Test func noWordHasTwoVerdicts() {
        let lists = [CoreLexiconWords.english, CoreLexiconWords.preferEnglish, CoreLexiconWords.preferVietnamese,
                     CoreLexiconWords.vietnamese, CoreLexiconWords.listedEnglish].map { Set(CoreLexicon.words($0)) }
        for (index, list) in lists.enumerated() {
            for other in lists[(index + 1)...] { #expect(list.intersection(other).isEmpty) }
        }
    }

    @Test func undoneWordsAreNeverEnglish() {
        for word in ["ass", "hiss", "iff", "buss", "poss"] { #expect(!CoreLexicon.shared.isEnglish(word)) }
    }

    @Test func tableSizes() {
        #expect(SyllableGrammar.standard.syllables.count == 3_439)
        #expect(SyllableGrammar.informal.syllables.count == 3_669)
        #expect(SyllableGrammar.standard.prefixes.count == 4_928)
        #expect(SyllableGrammar.informal.prefixes.count == 5_256)
        #expect(TonedSyllable.all().count == 15_798)
    }

    private static func section(_ start: String, until end: String) throws -> Substring {
        let text = try Repository.specification()
        let from = try #require(text.range(of: "\n" + start)), to = try #require(text.range(of: "\n" + end))
        return text[from.upperBound..<to.lowerBound]
    }
}
