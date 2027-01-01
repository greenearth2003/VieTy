import Foundation
import TypingCore

final class FakeEnvironment: TypingEnvironment {
    var now: TimeInterval = 1000
    var mouseDownCount: UInt64 = 7
    var isSecureInputOn = false
    var holder = SecureInputHolder.unknown
    private(set) var holderQuestions = 0

    func secureInputHolder(forClient bundleID: String?) -> SecureInputHolder {
        holderQuestions += 1
        return holder
    }
}

/// SplitMix64, so that a failing random run can be repeated from its seed.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }

    mutating func chance(_ percent: Int) -> Bool { Int.random(in: 0..<100, using: &self) < percent }
}

#if DEBUG
let isReleaseBuild = false
#else
let isReleaseBuild = true
#endif

/// Random tests do less in an unoptimised build, to keep the suite short.
func scaled(_ count: Int) -> Int { isReleaseBuild ? count : max(1, count / 40) }
