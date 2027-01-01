import Foundation
import TypingCore

/// Writes what happened in each app every 30 seconds, as counts. A line per event would carry the time of each word
/// and accent, and the rhythm of typing can reveal what was typed (docs/architecture.md, section 12).
final class DetailedLog {
    static let interval: TimeInterval = 30

    private let write: (DiagnosticLog.Entry, BundleID?) -> Void
    private var events: [BundleID?: [DiagnosticEvent: (count: Int, longest: DiagnosticEvent)]] = [:]
    private(set) var timer: Timer?

    init(write: @escaping (DiagnosticLog.Entry, BundleID?) -> Void) { self.write = write }

    deinit { timer?.invalidate() }

    func start(totals: [BundleID?: Diagnostics.Counters], until end: Date) {
        stop()
        for (app, counters) in totals { write(.total(counters), app) }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            self?.writeCounts()
            if end <= Date() { self?.stop() }
        }
        timer.tolerance = 3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Also writes what was collected since the last time.
    func stop() {
        timer?.invalidate()
        timer = nil
        writeCounts()
    }

    func add(_ event: DiagnosticEvent, app: BundleID?) {
        let old = events[app]?[event.withoutDuration]
        let longest = old.map { $0.longest.duration > event.duration ? $0.longest : event } ?? event
        events[app, default: [:]][event.withoutDuration] = ((old?.count ?? 0) + 1, longest)
    }

    private func writeCounts() {
        let collected = events
        events = [:]
        for (app, events) in collected {
            // Sorted, because the order of a dictionary says nothing and the order of typing must not show.
            for entry in events.values.sorted(by: { "\($0.longest)" < "\($1.longest)" }) {
                write(.count(entry.count, entry.longest), app)
            }
        }
    }
}

private extension DiagnosticEvent {
    /// Microseconds or milliseconds, or 0 for an event without one.
    var duration: Int {
        switch self {
        case .replacement(_, let duration), .slowClient(_, let duration): duration
        case .activated, .modeChosen, .trustChanged, .languageChanged: 0
        }
    }

    var withoutDuration: DiagnosticEvent {
        switch self {
        case .replacement(let outcome, _): .replacement(outcome, microseconds: 0)
        case .slowClient(let call, _): .slowClient(call: call, milliseconds: 0)
        case .activated, .modeChosen, .trustChanged, .languageChanged: self
        }
    }
}
