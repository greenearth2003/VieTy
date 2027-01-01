import VietEngine

/// Every text that one word may end as, whichever key a check failed at. Keys may stay as typed but never disappear.
struct PossibleTexts {
    private struct Live {
        var engine: Engine
        /// Without the tone that waits for the next key after Backspace.
        var shown: String
    }

    private var live: [Live]
    private var literal: Set<String> = []

    init() {
        // The words before decide how an ambiguous word ends.
        live = ["", "làm ", "the ", "user ", "x_"].map { before in
            var engine = Engine()
            for character in before.replacing("làm", with: "lafm") { _ = engine.handle(character) }
            return Live(engine: engine, shown: "")
        }
    }

    mutating func type(_ character: Character) {
        literal = Set(literal.map { $0 + String(character) })
        for index in live.indices {
            literal.insert(live[index].shown + String(character))
            _ = live[index].engine.handle(character)
            live[index].shown = live[index].engine.currentText
        }
    }

    mutating func backspace() {
        literal = Set(literal.map { String($0.dropLast()) })
        for index in live.indices {
            literal.insert(String(live[index].shown.dropLast()))
            _ = live[index].engine.backspace()
            live[index].shown = live[index].engine.currentText
        }
    }

    func texts() -> Set<String> {
        var texts = literal
        for state in live {
            var engine = state.engine
            texts.insert(state.shown)
            if let word = engine.handle(" ").committed { texts.insert(word.text) }
        }
        return texts
    }
}
