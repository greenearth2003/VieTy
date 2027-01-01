import Testing
@testable import VietEngine

/// Spec section 14, checked with random typing. A failure names the seed and the keys that lead to it.
@Suite struct PropertyTests {
    private static let lettersAndMarks = Array("aaeeoouuiyyssffrrxxjjwwddzznnggcchhttmpkqblvAOEDSWTN0123456789")
    private static let separators = Array(" .,@_/#'-\n")
    private static let words = CoreLexicon.words(CoreLexiconWords.english + "\n" + CoreLexiconWords.listedEnglish)
        + ["tieengs", "vieetj", "dduwowngf", "nguwowif", "xooong", "thuowr", "gias", "quys", "duong972", "tie6ng1"]

    @Test func screenAlwaysEndsWithTheCurrentText() {
        Self.sessions(count: scaled(300_000)) { random, seed, options in
            var screen = SimulatedScreen(options: options), log = ""
            for _ in 0..<16 {
                log += Self.step(&screen, &random)
                guard screen.problems.isEmpty else { break }
            }
            #expect(screen.problems.isEmpty, "seed \(seed), \(options), \(log)")
        }
    }

    /// The second way of spec 3.3: the app deletes, and the host writes the difference at the next change.
    @Test func hostsMayLeaveBackspaceToTheApp() {
        Self.sessions(count: scaled(50_000)) { random, seed, options in
            var engine = Engine(options: options), screen = "", shown = "", log = ""
            for _ in 0..<16 {
                if Int.random(in: 0..<4, using: &random) == 0 {
                    log += "⌫"
                    let wasComposing = engine.isComposing
                    _ = engine.backspace()
                    if !screen.isEmpty { screen.removeLast() }
                    shown = wasComposing ? String(shown.dropLast()) : engine.currentText
                } else {
                    let key = Self.lettersAndMarks.randomElement(using: &random)!
                    log.append(key)
                    let output = engine.handle(key)
                    let target = output.committed?.text ?? engine.currentText
                    screen.removeLast(shown.count)
                    screen += target
                    shown = engine.currentText
                    if output.key == .passThrough { screen.append(key) }
                }
                let isHealthy = shown.count == engine.currentText.count && screen.hasSuffix(shown)
                #expect(isHealthy, "seed \(seed), \(options), \(log)")
                guard isHealthy else { break }
            }
        }
    }

    /// 14.1, and the part of 14.7 that says how the keys got there does not matter.
    @Test func aWordDependsOnlyOnItsKeys() {
        Self.sessions(count: scaled(200_000)) { random, seed, options in
            var engine = Engine(options: options), log = "", isHeldRaw = false
            for _ in 0..<12 {
                if Int.random(in: 0..<5, using: &random) == 0 {
                    log += "⌫"
                    guard engine.isComposing else { break }
                    // On raw keys the composition returns only with the next key.
                    isHeldRaw = isHeldRaw || Engine.compose(engine.currentKeys, options: options)!.isLiteral
                    let keys = engine.currentKeys
                    _ = engine.backspace()
                    if isHeldRaw { continue }
                    // The documented exception: a capital that Backspace moved next to a small letter.
                    if !keys.hasPrefix(engine.currentKeys), Self.hasInnerCapital(engine.currentKeys) { return }
                } else {
                    isHeldRaw = false
                    let key = Self.lettersAndMarks.randomElement(using: &random)!
                    log.append(key)
                    guard engine.handle(key).key == .consume else { break }
                }
                let composition = Engine.compose(engine.currentKeys, options: options)
                #expect(composition?.text == engine.currentText, "seed \(seed), \(options), \(log)")
            }
            guard engine.isComposing else { return }
            var fresh = Engine(options: options)
            for key in engine.currentKeys { _ = fresh.handle(key) }
            let boundary = Self.separators.randomElement(using: &random)!
            #expect(engine.handle(boundary).committed == fresh.handle(boundary).committed, "seed \(seed), \(options), \(log)")
            #expect(engine.context == fresh.context, "seed \(seed), \(options), \(log)")
        }
    }

    @Test func resetLeavesNothingBehind() {
        Self.sessions(count: scaled(50_000)) { random, seed, options in
            var screen = SimulatedScreen(options: options), log = ""
            for _ in 0..<12 { log += Self.step(&screen, &random) }
            var used = screen.engine, fresh = Engine(options: options)
            used.reset()
            for _ in 0..<12 {
                let key = (Self.lettersAndMarks + Self.separators).randomElement(using: &random)!
                log.append(key)
                #expect(used.handle(key) == fresh.handle(key), "seed \(seed), \(options), \(log)")
            }
        }
    }

    /// 14.6: text that is not the composition is the keys as typed, apart from the two documented cases.
    @Test func restoredWordsAreExactlyTheTypedKeys() {
        Self.sessions(count: scaled(200_000)) { random, seed, options in
            var engine = Engine(options: options), typed = "", log = ""
            let word = Array(Self.words.randomElement(using: &random)!)
            let noise = (0..<4).map { _ in Self.lettersAndMarks.randomElement(using: &random)! }
            for key in word + noise + [" "] {
                log.append(key)
                let output = engine.handle(key)
                if output.key == .consume { typed.append(key); continue }
                if let committed = output.committed {
                    #expect(committed.keys == typed, "seed \(seed), \(options), \(log)")
                    #expect(committed.restored == (committed.text != committed.composed))
                    let hasUndo = Engine.compose(typed, options: options)?.hasUndo == true
                    let isMixedNumber = options.method == .vni && typed.last!.isNumber
                    if committed.restored, !hasUndo, !isMixedNumber {
                        #expect(committed.text == typed, "seed \(seed), \(options), \(log)")
                    }
                }
                typed = ""
            }
        }
    }

    @Test func longWordsStayLinear() {
        var engine = Engine()
        _ = engine.handle("a")
        for _ in 0..<2_000 { _ = engine.handle("a", origin: .autoRepeat) }
        #expect(engine.currentText == String(repeating: "a", count: 2_001))
        _ = engine.backspace()
        #expect(engine.currentText.count == 2_000)
        #expect(engine.commit().committed?.text.count == 2_000)
    }

    // MARK: Random typing

    private static func sessions(count: Int, _ body: (inout SeededGenerator, UInt64, EngineOptions) -> Void) {
        let base = UInt64.random(in: 0...UInt64.max)
        for offset in 0..<UInt64(count) {
            let seed = base &+ offset
            var random = SeededGenerator(seed: seed)
            let options = EngineOptions(
                method: Bool.random(using: &random) ? .telex : .vni,
                toneStyle: Bool.random(using: &random) ? .traditional : .modern,
                standaloneW: Bool.random(using: &random),
                restore: RestorePolicy.allCases.randomElement(using: &random)!,
                informalOnsets: Bool.random(using: &random))
            body(&random, seed, options)
        }
    }

    private static func hasInnerCapital(_ keys: String) -> Bool {
        zip(keys, keys.dropFirst()).contains { $0.isLowercase && $1.isUppercase }
    }

    private static func step(_ screen: inout SimulatedScreen, _ random: inout SeededGenerator) -> String {
        switch Int.random(in: 0..<20, using: &random) {
        case 0..<11:
            let key = lettersAndMarks.randomElement(using: &random)!
            screen.type(key)
            return String(key)
        case 11..<15:
            screen.backspace()
            return "⌫"
        case 15:
            screen.repeatKey()
            return "↻"
        case 16:
            screen.flip()
            return "⇄"
        case 17:
            let digit = "0123456789".randomElement(using: &random)!
            screen.type(digit, origin: .keypad)
            return "№\(digit)"
        case 18 where Int.random(in: 0..<4, using: &random) == 0:
            screen.commit()
            return "⎋"
        default:
            let key = separators.randomElement(using: &random)!
            screen.type(key)
            return String(key)
        }
    }
}
