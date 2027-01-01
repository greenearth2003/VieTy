import Foundation
import Testing
@testable import TypingCore

/// docs/architecture.md, section 13.3. Meaningful only in an optimised build.
@Suite(.serialized, .enabled(if: isReleaseBuild)) struct PerformanceTests {
    /// Answers at once and costs nothing, so that only VieTy is measured.
    private final class InstantClient: TextClient {
        let bundleID: String? = "com.apple.TextEdit"
        let supportsDocumentAccess = true
        private var units: [UInt16] = []
        func selection() -> NSRange? { NSRange(location: units.count, length: 0) }
        func text(in range: NSRange) -> String? {
            range.location + range.length <= units.count
                ? String(decoding: units[range.location..<range.location + range.length], as: UTF16.self) : nil
        }
        func insert(_ text: String, replacing range: NSRange?) {
            if let range { units.removeSubrange(range.location..<range.location + range.length) }
            units += text.utf16
        }
        func setMarked(_ text: String) {}
        func receive(_ key: TestKey) {
            if case .character(let character) = key { units += String(character).utf16 }
            if key == .backspace, !units.isEmpty { units.removeLast() }
            if units.count > 2000 { units.removeAll() }
        }
    }

    private func type(_ count: Int, measure: ((Duration) -> Void)? = nil) {
        let environment = FakeEnvironment()
        let hub = TypingHub(environment: environment)
        var keys = RandomKeys(seed: 1)
        var session = TypingSession(hub: hub), client = InstantClient()
        let clock = ContinuousClock()
        for index in 0..<count {
            if index % 5000 == 0 {
                session.deactivate(client: client)
                (session, client) = (TypingSession(hub: hub), InstantClient())
            }
            environment.now += 0.1
            let key = keys.next(), input = key.input()
            var disposition = KeyDisposition.handled
            let time = clock.measure { disposition = session.handle(input, client: client) }
            measure?(time)
            if disposition == .returnedToApp { client.receive(key) }
        }
    }

    @Test func aKeyTakesLessThanAMillisecond() {
        var times: [Duration] = []
        type(200_000) { times.append($0) }
        times.sort()
        let median = times[times.count / 2], slowest = times[times.count * 99 / 100]
        print("one key: median \(median), 99th percentile \(slowest)")
        #expect(slowest < .milliseconds(1))
    }

    @Test func memoryLevelsOff() throws {
        type(200_000)
        let before = try memoryInUse()
        type(1_000_000)
        let growth = try memoryInUse() - before
        print("memory growth after a million keys: \(growth / 1024) KB")
        #expect(growth < 8 << 20)
    }

    private func memoryInUse() throws -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        try #require(result == KERN_SUCCESS)
        return Int(info.phys_footprint)
    }
}
