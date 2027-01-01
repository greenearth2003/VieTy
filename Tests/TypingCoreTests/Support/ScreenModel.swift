import VietEngine

/// What a perfect app shows: the engine's own output, applied to a string with the caret at its end.
struct ScreenModel {
    private(set) var text: String
    private var engine: Engine
    /// Marked words cannot be reached again after they ended.
    private let reopensWords: Bool

    init(before: String, options: EngineOptions = EngineOptions(), reopensWords: Bool) {
        text = before
        engine = Engine(options: options)
        self.reopensWords = reopensWords
    }

    /// What the flip key has taught so far. Applies from the next word.
    mutating func learn(_ learned: [String: Verdict]) {
        if !engine.isComposing { engine.learned = learned }
    }

    mutating func press(_ key: TestKey, isRepeat: Bool = false, isKeypad: Bool = false) {
        switch key {
        case .character(let character):
            apply(engine.handle(character, origin: isKeypad ? .keypad : isRepeat ? .autoRepeat : .press)) { $0.append(character) }
        case .enter: apply(engine.handle("\n")) { $0.append("\n") }
        case .tab: apply(engine.handle("\t")) { $0.append("\t") }
        case .backspace:
            let output = engine.isComposing || reopensWords ? engine.backspace() : engine.commit()
            apply(output) { if !$0.isEmpty { $0.removeLast() } }
        case .flip: if engine.isComposing || reopensWords { apply(engine.toggleRaw()) { _ in } }
        default: apply(engine.commit()) { _ in }
        }
    }

    private mutating func apply(_ output: EngineOutput, app: (inout String) -> Void) {
        text.removeLast(output.edit.deleteCount)
        text += output.edit.insert
        if output.key == .passThrough { app(&text) }
    }
}
