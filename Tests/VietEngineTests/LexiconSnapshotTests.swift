import Foundation
import Testing
@testable import VietEngine

/// Spec 14.4: the syllables that `CoreLexicon` turns back into English keys at a space.
/// If a lexicon change is intended, review the difference and record it with
/// `VIETY_UPDATE_SNAPSHOT=1 scripts/swiftw test --filter LexiconSnapshotTests`.
@Suite struct LexiconSnapshotTests {
    private static let file = Repository.root.appending(path: "Tests/VietEngineTests/Fixtures/LexiconSnapshot.txt")

    @Test func changedSyllablesAreTheReviewedOnes() throws {
        let telex = Self.changed(.telex), afterVietnamese = Self.changed(.telex, after: "anh "), vni = Self.changed(.vni)
        #expect(telex.count == 125)
        #expect(afterVietnamese.count == 73)
        #expect(vni.count == 6)

        let current = [("Telex, no context", telex), ("Telex, after anh", afterVietnamese), ("VNI, no context", vni)]
            .map { "# \($0.0): \($0.1.count)\n" + $0.1.joined(separator: "\n") + "\n" }
            .joined(separator: "\n")
        if ProcessInfo.processInfo.environment["VIETY_UPDATE_SNAPSHOT"] != nil {
            try current.write(to: Self.file, atomically: true, encoding: .utf8)
        }
        let reviewed = try String(contentsOf: Self.file, encoding: .utf8)
        let difference = current.split(separator: "\n").difference(from: reviewed.split(separator: "\n"))
        #expect(difference.isEmpty)
    }

    /// Each entry is "keys composition", typed with marks next to their letters and the tone last.
    private static func changed(_ method: TypingMethod, after context: String = "") -> [String] {
        var start = Engine(options: EngineOptions(method: method))
        for key in context { _ = start.handle(key) }
        return TonedSyllable.all().compactMap { syllable in
            if method == .telex, syllable.hasPlainDoubleO { return nil }
            var engine = start
            let keys = syllable.keys(method)
            for key in keys { _ = engine.handle(key) }
            let composed = engine.currentText
            return engine.handle(" ").committed?.text == composed ? nil : "\(keys) \(composed)"
        }
    }
}
