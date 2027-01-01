import OSLog
import TypingCore

/// The only place that writes to the system log. Its types have no case for characters, keys, lengths or positions,
/// so everything can be public. See docs/architecture.md, section 12.
enum DiagnosticLog {
    enum Event: String {
        case settingsAppDidNotOpen, secureInputWarningShown, secureInputWarningHidden
    }

    enum Entry: Equatable {
        /// Everything since VieTy started.
        case total(Diagnostics.Counters)
        /// How often this happened since the last entry. A duration in it is the longest one.
        case count(Int, DiagnosticEvent)
    }

    private static let logger = Logger(subsystem: "org.viety", category: "typing")

    static func write(_ event: Event) { logger.notice("\(event.rawValue, privacy: .public)") }

    static func write(_ entry: Entry, app: BundleID?) {
        let text = switch entry {
        case .total(let counters): String(describing: counters)
        case .count(let count, let event): "\(count) x \(event)"
        }
        logger.notice("\(app?.rawValue ?? "unknown app", privacy: .public): \(text, privacy: .public)")
    }
}
