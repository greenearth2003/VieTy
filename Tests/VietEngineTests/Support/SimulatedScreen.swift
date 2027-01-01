import VietEngine

/// A document with the caret at its end, and a host that applies every output as in spec 3.3.
struct SimulatedScreen {
    var engine: Engine
    private(set) var text = ""
    private(set) var problems: [String] = []
    private(set) var committed: [CommittedWord] = []
    private var previousKey: Character = " "

    init(options: EngineOptions = EngineOptions(), lexicon: any Lexicon = CoreLexicon.shared) {
        engine = Engine(options: options, lexicon: lexicon)
    }

    mutating func type(_ character: Character, origin: KeyOrigin = .press) {
        previousKey = character
        apply(engine.handle(character, origin: origin)) { $0.append(character) }
    }

    mutating func repeatKey() { type(previousKey, origin: .autoRepeat) }

    mutating func backspace() {
        let before = engine.isComposing ? engine.currentText.count : nil
        apply(engine.backspace()) { if !$0.isEmpty { $0.removeLast() } }
        if let before, engine.currentText.count != before - 1 {
            problems.append("Backspace changed the length from \(before) to \(engine.currentText.count)")
        }
    }

    mutating func flip() { apply(engine.toggleRaw()) { _ in } }
    mutating func commit() { apply(engine.commit()) { _ in } }

    /// Types a string with the symbols of spec section 13.
    mutating func replay(_ symbols: String) {
        var origin = KeyOrigin.press
        for symbol in symbols {
            switch symbol {
            case "⌫": backspace()
            case "⇄": flip()
            case "⎋": commit()
            case "↻": repeatKey()
            case "№": origin = .keypad; continue
            case "␣": type(" ", origin: origin)
            case "⏎": type("\n", origin: origin)
            default: type(symbol, origin: origin)
            }
            origin = .press
        }
    }

    private mutating func apply(_ output: EngineOutput, app: (inout String) -> Void) {
        let edit = output.edit
        if edit.deleteCount > text.count {
            problems.append("deletes more than there is")
            return
        }
        let removed = text.suffix(edit.deleteCount)
        if let first = removed.first, first == edit.insert.first { problems.append("the edit is not minimal") }
        text.removeLast(edit.deleteCount)
        text += edit.insert
        if let word = output.committed { committed.append(word) }
        if output.key == .passThrough { app(&text) }

        let current = engine.currentText
        if !text.hasSuffix(current) { problems.append("the screen \(text) does not end with \(current)") }
        if current.utf16.count != current.count { problems.append("\(current) is not one UTF-16 unit per character") }
        if engine.isComposing == current.isEmpty { problems.append("isComposing disagrees with the text") }
    }

    /// The screen after `symbols`, written with the same symbols.
    static func result(of symbols: String, options: EngineOptions = EngineOptions(),
                       lexicon: any Lexicon = CoreLexicon.shared) -> String {
        var screen = SimulatedScreen(options: options, lexicon: lexicon)
        screen.replay(symbols)
        return String(screen.text.map { $0 == " " ? "␣" : $0 == "\n" ? "⏎" : $0 })
    }
}
