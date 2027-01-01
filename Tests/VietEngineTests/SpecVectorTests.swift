import Testing
import VietEngine

/// One row of the tables in spec section 13.
struct SpecVector: CustomTestStringConvertible, Sendable {
    let number: Int
    let keys: String
    let options: EngineOptions
    let expected: String

    var testDescription: String { "\(number): \(keys)" }

    static let all: [SpecVector] = specVectorTable
        .split(separator: "\n")
        .map { line in
            let fields = line.drop(while: \.isWhitespace).split(separator: "\t", omittingEmptySubsequences: false)
            precondition(fields.count == 5, "damaged fixture row: \(line)")
            return SpecVector(number: Int(fields[0])!, keys: String(fields[1]),
                              options: options(method: fields[2], list: fields[3]), expected: String(fields[4]))
        }

    private static func options(method: Substring, list: Substring) -> EngineOptions {
        var options = EngineOptions(method: method == "VNI" ? .vni : .telex)
        for option in list.split(separator: ",") {
            switch option.drop(while: \.isWhitespace) {
            case "-": break
            case "toneStyle .modern": options.toneStyle = .modern
            case "standaloneW": options.standaloneW = true
            case "informalOnsets": options.informalOnsets = true
            case "restore .illegalOnly": options.restore = .illegalOnly
            case "restore .off": options.restore = .off
            case let unknown: preconditionFailure("unknown option in the fixture: \(unknown)")
            }
        }
        return options
    }
}

@Suite struct SpecVectorTests {
    @Test func everyVectorIsLoaded() {
        #expect(SpecVector.all.count == 535)
        #expect(specVectorCount == 535)
        #expect(SpecVector.all.map(\.number) == Array(1...535))
    }

    @Test(arguments: SpecVector.all) func screenAfterTyping(_ vector: SpecVector) {
        var screen = SimulatedScreen(options: vector.options)
        screen.replay(vector.keys)
        let result = String(screen.text.map { $0 == " " ? "␣" : $0 == "\n" ? "⏎" : $0 })
        #expect(result == vector.expected)
        #expect(screen.problems.isEmpty)
    }
}
