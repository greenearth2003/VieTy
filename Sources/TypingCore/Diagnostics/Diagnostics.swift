import Foundation

/// Counts per app, kept in memory and lost on quit. Details are passed on only while the user has switched them on.
public final class Diagnostics {
    public struct Counters: Sendable, Hashable {
        public internal(set) var directWords = 0
        public internal(set) var markedWords = 0
        public internal(set) var matchedReplacements = 0
        public internal(set) var staleReplacements = 0
        public internal(set) var droppedWords = 0
        public internal(set) var slowCalls = 0
    }

    public static let detailDuration: TimeInterval = 600
    /// An app without a usable ID is counted under nil.
    public private(set) var counters: [BundleID?: Counters] = [:]
    private var details: (until: TimeInterval, sink: (BundleID?, DiagnosticEvent) -> Void)?

    public init() {}

    /// Ends by itself, after ten minutes at the latest.
    public func startDetails(now: TimeInterval, lasting duration: TimeInterval = detailDuration,
                             sink: @escaping (BundleID?, DiagnosticEvent) -> Void) {
        details = (now + min(duration, Self.detailDuration), sink)
    }

    public func stopDetails() { details = nil }

    func record(_ event: DiagnosticEvent, app: BundleID?, now: TimeInterval) {
        count(event, app: app)
        guard let details else { return }
        if now < details.until { details.sink(app, event) } else { stopDetails() }
    }

    private func count(_ event: DiagnosticEvent, app: BundleID?) {
        switch event {
        case .modeChosen(.direct, _): counters[app, default: Counters()].directWords += 1
        case .modeChosen(.marked, _): counters[app, default: Counters()].markedWords += 1
        case .replacement(.matched, _): counters[app, default: Counters()].matchedReplacements += 1
        case .replacement(.stale, _): counters[app, default: Counters()].staleReplacements += 1
        case .replacement(.dropped, _), .replacement(.noCaret, _):
            counters[app, default: Counters()].droppedWords += 1
        case .slowClient: counters[app, default: Counters()].slowCalls += 1
        case .activated, .trustChanged, .languageChanged: break
        }
    }
}
