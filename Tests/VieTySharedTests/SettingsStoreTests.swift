import Foundation
import Testing
@testable import VieTyShared

@Suite struct SettingsStoreTests {
    private let hub = MemoryHub()

    private func store(_ storage: MemoryStorage, schema: SettingsSchema = .current) -> SettingsStore {
        SettingsStore(storage: storage, channel: hub.connect(), schema: schema)
    }

    @Test func aChangeWritesOnlyItsKeysAndPostsOnce() {
        let storage = MemoryStorage(["future": "kept"])
        let store = store(storage)
        store.update { $0.options.method = .vni }
        #expect(storage.writes == [["method", "schemaVersion"]])
        store.update { $0.options.toneStyle = .modern }
        #expect(storage.writes.last == ["toneStyle"])
        #expect(hub.posts == 2)
        #expect(storage.values["future"] as? String == "kept")
        #expect(storage.values["schemaVersion"] as? Int == 1)
    }

    @Test func nothingIsWrittenWithoutAChange() {
        let storage = MemoryStorage()
        let store = store(storage)
        store.update { $0.mode = .vietnamese }
        #expect(storage.writes.isEmpty)
        #expect(hub.posts == 0)
    }

    @Test func theOtherProcessSeesTheChange() {
        let storage = MemoryStorage()
        let settingsApp = store(storage), inputMethod = store(storage)
        var received: [TypingSettings] = []
        inputMethod.onChange = { received.append($0) }
        settingsApp.update { $0.options.restore = .off }
        #expect(inputMethod.settings.options.restore == .off)
        #expect(received.count == 1)
    }

    @Test func anUpdateStartsFromTheStoredValues() {
        let storage = MemoryStorage()
        // No notification reaches the window, as when one is still on its way.
        let deafHub = MemoryHub()
        let window = SettingsStore(storage: storage, channel: deafHub.connect(), schema: .current)
        store(storage).update { $0.learnedWords["docs"] = .english }
        #expect(window.settings.learnedWords.isEmpty)
        window.update { $0.learnedWords["theme"] = .english }
        #expect(window.settings.learnedWords == ["docs": .english, "theme": .english])
        window.update { $0.learnedWords["docs"] = nil }
        withExtendedLifetime(deafHub) {}
        #expect(storage.values["learnedWords"] as? [String: String] == ["theme": "english"])
    }

    @Test func unreadableEntriesStayUntilTheMapIsCleared() {
        let storage = MemoryStorage(["learnedWords": ["docs": "english", "new": "futureValue"]])
        let store = store(storage)
        #expect(store.damagedKeys == [.learnedWords])
        store.update { $0.learnedWords["as"] = .vietnamese }
        #expect(storage.values["learnedWords"] as? [String: String]
            == ["docs": "english", "new": "futureValue", "as": "vietnamese"])
        store.update { $0.learnedWords = [:] }
        #expect((storage.values["learnedWords"] as? [String: String])?.isEmpty == true)
        #expect(store.damagedKeys.isEmpty)
    }

    @Test func settingADamagedValueRepairsIt() {
        let storage = MemoryStorage(["method": 12, "toneStyle": "modern"])
        let store = store(storage)
        #expect(store.damagedKeys == [.method])
        store.update { $0.options.method = .vni }
        #expect(storage.values["method"] as? String == "vni")
        #expect(store.damagedKeys.isEmpty)
        #expect(store.settings.options.toneStyle == .modern)
    }

    // MARK: Versions

    private let renaming = SettingsSchema(version: 3, migrations: [
        1: { $0["method"] = $0.removeValue(forKey: "typing") },
        2: { $0["toneStyle"] = ($0["toneStyle"] as? String) == "new" ? "modern" : "traditional" },
    ])

    @Test func oldValuesAreMigratedInOrder() {
        let versions: [[String: Any]] = [[:], ["schemaVersion": 1], ["schemaVersion": "damaged"]]
        for version in versions {
            let storage = MemoryStorage(version.merging(["typing": "vni", "toneStyle": "new"]) { $1 })
            let store = store(storage, schema: renaming)
            #expect(store.settings.options.method == .vni)
            #expect(store.settings.options.toneStyle == .modern)
            #expect(storage.writes.isEmpty, "reading must not write")

            store.update { $0.showsStatusItem = false }
            #expect(storage.values["typing"] == nil)
            #expect(storage.values["method"] as? String == "vni")
            #expect(storage.values["schemaVersion"] as? Int == 3)
        }
    }

    @Test func aStartedMigrationIsNotRepeated() {
        let store = store(MemoryStorage(["schemaVersion": 2, "method": "vni", "toneStyle": "new"]), schema: renaming)
        #expect(store.settings.options.method == .vni)
        #expect(store.settings.options.toneStyle == .modern)
    }

    @Test func aNewerVersionIsReadAndKept() {
        let storage = MemoryStorage(["schemaVersion": 9, "method": "vni", "restore": "someday", "extra": 1])
        let store = store(storage)
        #expect(store.settings.options.method == .vni)
        #expect(store.settings.options.restore == .full)
        store.update { $0.options.standaloneW = true }
        #expect(storage.writes == [["standaloneW"]])
        #expect(storage.values["schemaVersion"] as? Int == 9)
        #expect(storage.values["restore"] as? String == "someday")
    }
}

@Suite struct ModelTests {
    @Test func modeMemoryKeepsTheNewestApps() {
        var memory = AppModeMemory()
        for index in 0..<250 { memory.remember(.english, for: "app.\(index)") }
        #expect(memory.entries.count == AppModeMemory.limit)
        #expect(memory["app.49"] == nil)
        #expect(memory["app.50"] == .english)
        memory.remember(.vietnamese, for: "app.50")
        #expect(memory.entries.first == .init(bundleID: "app.50", mode: .vietnamese))
        #expect(memory.entries.count == AppModeMemory.limit)
    }

    @Test func shortcutsComeFromEventFlags() {
        // 0x40101 holds the left Control bit and a device bit as NSEvent reports them; 1 << 16 is Caps Lock.
        let shortcut = Shortcut(keyCode: 49, eventFlags: 0x40101 | 1 << 17 | 1 << 16)
        #expect(shortcut == .defaultToggle)
        #expect(shortcut.spokenName == "Control Shift Space")
        #expect(Shortcut(keyCode: 6, modifiers: [.command, .shift, .option, .control]).symbols == "⌃⌥⇧⌘Z")
    }

    @Test func holderOfSecureInput() {
        #expect(SecureInput.holderProcessID(inConsoleUsers: nil) == nil)
        #expect(SecureInput.holderProcessID(inConsoleUsers: [["kCGSSessionUserIDKey": 502]]) == nil)
        #expect(SecureInput.holderProcessID(inConsoleUsers: [["kCGSSessionSecureInputPID": 0]]) == nil)
        #expect(SecureInput.holderProcessID(inConsoleUsers: [["a": 1], ["kCGSSessionSecureInputPID": 812]]) == 812)
    }
}

@Suite struct SystemServiceTests {
    /// A domain given as a path is stored in that file, so the test leaves ~/Library/Preferences alone.
    @Test func preferencesAreSharedByTwoStorages() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appending(path: ".build/shared-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let path = folder.appending(path: "settings").path
        let first = PreferencesStorage(domain: path), second = PreferencesStorage(domain: path)
        #expect(first.read().isEmpty)
        first.write(["method": "vni", "learnedWords": ["docs": "english"], "old": 1], removing: [])
        #expect(second.read()["method"] as? String == "vni")
        second.write(["method": "telex"], removing: ["old"])
        #expect(first.read().keys.sorted() == ["learnedWords", "method"])
        #expect(first.read()["method"] as? String == "telex")
    }

    @MainActor @Test func aPostArrivesWithoutContent() async throws {
        let name = "org.viety.test.\(UUID().uuidString)"
        let sender = DistributedChangeChannel(name: name), receiver = DistributedChangeChannel(name: name)
        var count = 0
        receiver.onChange = { count += 1 }
        sender.post()
        for _ in 0..<100 where count == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(count == 1)
    }
}
