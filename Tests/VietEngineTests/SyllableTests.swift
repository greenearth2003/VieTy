import Testing
@testable import VietEngine

/// Spec 14.3 to 14.5, over every legal syllable.
@Suite struct SyllableTests {
    private static let syllables: [TonedSyllable] = {
        let all = TonedSyllable.all()
        return isReleaseBuild ? all : all.enumerated().filter { $0.offset % 7 == 0 }.map(\.element)
    }()

    @Test(arguments: TypingMethod.allCases) func everySyllableCanBeTyped(_ method: TypingMethod) {
        let options = EngineOptions(method: method)
        for syllable in Self.syllables where !(method == .telex && syllable.hasPlainDoubleO) {
            for keys in [syllable.keys(method), syllable.keysWithToneAfterVowel(method)] {
                let result = Engine.compose(keys, options: options)
                #expect(result.map { syllable.matches($0.text) && $0.isLegalSyllable } == true,
                        "\(keys) gives \(result?.text ?? "nil")")
            }
        }
    }

    @Test func plainDoubleONeedsAThirdKeyInTelex() {
        for syllable in Self.syllables where syllable.hasPlainDoubleO {
            let keys = syllable.keys(.telex).replacing("oo", with: "ooo")
            #expect(Engine.compose(keys).map { syllable.matches($0.text) } == true, "\(keys)")
        }
    }

    @Test(arguments: TypingMethod.allCases) func aSpaceChangesNothingWithoutALexicon(_ method: TypingMethod) {
        for syllable in Self.syllables where !(method == .telex && syllable.hasPlainDoubleO) {
            var engine = Engine(options: EngineOptions(method: method), lexicon: EmptyLexicon())
            for key in syllable.keys(method) { _ = engine.handle(key) }
            let committed = engine.handle(" ").committed
            #expect(committed.map { syllable.matches($0.text) } == true, "\(syllable.keys(method))")
        }
    }

    @Test(arguments: TypingMethod.allCases) func backspaceRemovesOneBaseLetterAtATime(_ method: TypingMethod) {
        for syllable in Self.syllables where !(method == .telex && syllable.hasPlainDoubleO) {
            var engine = Engine(options: EngineOptions(method: method))
            for key in syllable.keys(method) { _ = engine.handle(key) }
            var expected = TonedSyllable.baseLetters(syllable.toneless)
            while !expected.isEmpty {
                expected.removeLast()
                _ = engine.backspace()
                #expect(TonedSyllable.baseLetters(engine.currentText) == expected, "\(syllable.keys(method))")
            }
            #expect(!engine.isComposing)
        }
    }
}
