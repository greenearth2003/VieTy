import Testing
@testable import VietEngine

/// Spec section 15. Only an optimised build says anything about speed:
/// `scripts/swiftw test -c release --filter PerformanceTests`.
@Suite(.serialized, .enabled(if: isReleaseBuild)) struct PerformanceTests {
    @Test func everyCallIsFast() {
        let text = "tooi ddang vieets tieengs Vieetj, nguwowif dduwowngf office necessary user this data config "
        var engine = Engine()
        let clock = ContinuousClock()
        var handles: [Duration] = [], backspaces: [Duration] = [], others: [Duration] = []
        for round in 0..<2_000 {
            for (index, key) in text.enumerated() {
                handles.append(clock.measure { _ = engine.handle(key) })
                if (index + round).isMultiple(of: 11) { backspaces.append(clock.measure { _ = engine.backspace() }) }
                if (index + round).isMultiple(of: 37) { others.append(clock.measure { _ = engine.toggleRaw() }) }
                if (index + round).isMultiple(of: 101) { others.append(clock.measure { _ = engine.commit() }) }
            }
        }
        for (name, samples) in [("handle", handles), ("backspace", backspaces), ("toggleRaw, commit", others)] {
            let sorted = samples.sorted()
            let median = sorted[sorted.count / 2], p99 = sorted[sorted.count * 99 / 100]
            print("\(name): median \(median), p99 \(p99), max \(sorted.last!), \(sorted.count) calls")
            #expect(median < .microseconds(5))
            #expect(p99 < .microseconds(50))
        }
    }

    @Test func tablesAreBuiltQuickly() {
        let clock = ContinuousClock()
        let time = clock.measure {
            _ = SyllableGrammar(informalOnsets: false)
            _ = CoreLexicon()
        }
        print("tables: \(time)")
        #expect(time < .milliseconds(50))
    }
}
