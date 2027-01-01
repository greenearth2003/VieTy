import Foundation
import VietEngine

#if DEBUG
let isReleaseBuild = false
#else
let isReleaseBuild = true
#endif

/// Random tests and full sweeps do less in an unoptimised build, to keep the suite short.
func scaled(_ count: Int) -> Int { isReleaseBuild ? count : max(1, count / 50) }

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
}

struct EmptyLexicon: Lexicon {
    func verdict(forKeys keys: String) -> Verdict? { nil }
    func isEnglish(_ word: String) -> Bool { false }
    func isEnglishFunctionWord(_ word: String) -> Bool { false }
    func isPlainVietnamese(_ word: String) -> Bool { false }
}

enum Repository {
    static let root = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func specification() throws -> String {
        try String(contentsOf: root.appending(path: "docs/engine-spec.md"), encoding: .utf8)
    }
}
