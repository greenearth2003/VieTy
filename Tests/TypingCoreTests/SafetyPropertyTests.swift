import Foundation
import Testing
import VietEngine
@testable import TypingCore

/// Text that is not the current word never changes, whatever the app does wrong.
@Suite struct SafetyPropertyTests {
    private static let suggestions = Fault.inlineSuggestion(["anh.vn", "ánh.vn", "laf.com", "là.com", "tiếng", "đang"])

    /// Apps as they are known to fail.
    static let singleFaults: [[Fault]] = [
        [], [.ignoresRanges], [.noDocumentAccess], [.zeroCaretNoText], [.chromiumCache(0.25)], [.chromiumCache(0.9)],
        [.chromiumAnswersOneByOne(0.05)], [.chromiumAnswersOneByOne(0.3)], [.chromiumAnswersOneByOne(0.9)],
        [.staleUntilPlainKey], [.appliesLate(1)], [.appliesLate(4)], [suggestions], [.firstKeyMustBeReal], [.cellEntersEditMode],
        [.takesTextAway(NSRange(location: 0, length: 1))], [.takesTextAway(NSRange(location: 1, length: 0))],
        [.hiddenTerminalField], [.renumbersPositions], [.swallowsKeyAfterCommit], [.backspaceNotForwarded],
        [.autocorrects(["la": "là lá", "an": "a", "user": "users"])], [.deactivatesAfterEdit(0.02)], [.deactivatesAfterEdit(0.5)],
        [.nilAnswers], [.wrongLengthAnswers], [.slow(0.02)], [.slow(0.2)], [.returnSendsMessage],
    ]

    /// With these faults a short word can match an outdated or renumbered text by coincidence. Runs of 60,000
    /// sessions with 60 keys each damaged at most 3 words with one fault and 14 with combined faults, all while the
    /// app was late, so these tests allow a few.
    private static func canCoincide(_ faults: Set<Fault>) -> Bool {
        faults.contains(.renumbersPositions) || faults.contains {
            switch $0 {
            case .chromiumCache, .chromiumAnswersOneByOne, .staleUntilPlainKey, .appliesLate: true
            default: false
            }
        }
    }

    @Test(arguments: singleFaults)
    func oneFault(faults: [Fault]) {
        check(sessions: 1500) { _ in Set(faults) }
    }

    @Test func combinedFaults() {
        check(sessions: 20_000) { generator in
            let count = Int.random(in: 2...4, using: &generator)
            return Set((0..<count).flatMap { _ in Self.singleFaults.randomElement(using: &generator)! })
        }
    }

    private func check(sessions: Int, faults: (inout SeededGenerator) -> Set<Fault>) {
        var coincidences: [String] = []
        forEachSeed(sessions) { seed in
            var generator = SeededGenerator(seed: seed &* 31)
            let faults = faults(&generator)
            let problems = Self.run(seed: seed, faults: faults)
            if problems.isEmpty { return }
            if Self.canCoincide(faults) {
                coincidences.append("seed \(seed), \(faults): \(problems)")
            } else {
                Issue.record("seed \(seed), \(faults): \(problems)")
            }
        }
        if !coincidences.isEmpty { print("coincidences: \(coincidences.count) in \(scaled(sessions)) sessions") }
        #expect(coincidences.count <= 1 + scaled(sessions) / 2000, "\(coincidences)")
    }

    static func run(seed: UInt64, faults: Set<Fault>, keyCount: Int = 60) -> [String] {
        var keys = RandomKeys(seed: seed)
        let app = ["org.example.unknown", "com.apple.TextEdit", "com.google.Chrome", "com.microsoft.VSCode"]
            .randomElement(using: &keys.generator)!
        var settings = SessionSettings()
        settings.engineOptions.standaloneW = keys.generator.chance(20)
        if keys.generator.chance(20) { settings.overrides[app] = .withoutUnderline }
        let typist = Typist(before: ["", "a a ", "la an la ", "xin chaof"].randomElement(using: &keys.generator)!,
                            after: ["", " la", "an"].randomElement(using: &keys.generator)!,
                            app: app, faults: faults, settings: settings)
        var renumbering = SeededGenerator(seed: seed &+ 1)
        typist.nextRenumbering = { Int.random(in: 0...3, using: &renumbering) }

        for _ in 0..<keyCount {
            typist.keyInterval = Double.random(in: 0.02...0.25, using: &keys.generator)
            if keys.generator.chance(4) { disturb(typist, &keys.generator) }
            typist.press(keys.next())
        }
        typist.client.settle()
        return typist.client.violations
    }

    private static func disturb(_ typist: Typist, _ generator: inout SeededGenerator) {
        let length = typist.client.document.units.count
        switch Int.random(in: 0..<10, using: &generator) {
        case 0:
            let isLost = typist.session.caret.expected != typist.client.document.selection.location
            typist.click(at: Int.random(in: 0...length, using: &generator))
            if isLost { waitForSlowApps(typist) }
        case 1:
            // Without fixed positions, a move to another place with the same text cannot be noticed.
            if typist.client.faults.contains(.renumbersPositions) { break }
            typist.client.placeCaret(at: Int.random(in: 0...length, using: &generator))
            waitForSlowApps(typist)
        case 2: typist.press([.left, .right, .down, .escape].randomElement(using: &generator)!)
        case 3: typist.press([.enter, .tab].randomElement(using: &generator)!)
        case 4: typist.press([.selectAll, .copy, .paste, .undo, .wordBackspace].randomElement(using: &generator)!)
        case 5: typist.press(.flip)
        case 6: typist.pause()
        case 8:
            // English for a few keys, or for the rest of the session.
            typist.press(.toggle)
        case 7:
            typist.client.insertBehindOurBack("la ", at: 0)
            waitForSlowApps(typist)
        default:
            typist.session.deactivate(client: typist.client)
            typist.environment.now += Double.random(in: 0...0.5, using: &generator)
            typist.session.activate(client: typist.client)
        }
    }

    /// What a script changes, or a click when VieTy does not know where the caret was, cannot be noticed until
    /// the app reports it (docs/architecture.md, section 4.5).
    private static func waitForSlowApps(_ typist: Typist) {
        if typist.client.reportsLate { typist.pause() }
    }
}
