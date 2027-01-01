public enum TypingMethod: String, Sendable, Hashable, Codable, CaseIterable { case telex, vni }

/// Where the tone goes in open `oa`, `oe`, `uy`: `hòa` (traditional) or `hoà` (modern).
public enum ToneStyle: String, Sendable, Hashable, Codable, CaseIterable { case traditional, modern }

/// What the engine may change when a word ends.
/// - off: nothing.
/// - illegalOnly: words that are not complete syllables return to their raw keys.
/// - full: English words are restored too, using the lexicon and the language context.
public enum RestorePolicy: String, Sendable, Hashable, Codable, CaseIterable { case off, illegalOnly, full }

public struct EngineOptions: Sendable, Hashable, Codable {
    public var method: TypingMethod
    public var toneStyle: ToneStyle
    /// Telex only: `w` with nothing to modify types `ư`.
    public var standaloneW: Bool
    public var restore: RestorePolicy
    /// Accepts `z` and `dz` as onsets (`zậy`, `dzô`).
    public var informalOnsets: Bool

    public init(method: TypingMethod = .telex, toneStyle: ToneStyle = .traditional,
                standaloneW: Bool = false, restore: RestorePolicy = .full, informalOnsets: Bool = false) {
        self.method = method
        self.toneStyle = toneStyle
        self.standaloneW = standaloneW
        self.restore = restore
        self.informalOnsets = informalOnsets
    }
}
