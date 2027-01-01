import Carbon
import Testing
import VietEngine
@testable import VieTySettings
import VieTyShared

@MainActor @Suite struct SettingsModelTests {
    @Test func bindingsSaveAtOnce() {
        let model = makeModel()
        model.binding(\.options.method).wrappedValue = .vni
        #expect(model.settings.options.method == .vni)
        #expect(model.binding(\.options.method).wrappedValue == .vni)
    }

    /// The store calls the model after a change, but it must not keep it, or itself, in memory.
    @Test func aClosedModelAndItsStoreAreReleased() {
        weak var store: SettingsStore?
        weak var model: SettingsModel?
        do {
            let newStore = SettingsStore(storage: MemoryStorage(), channel: SilentChannel())
            let newModel = SettingsModel(store: newStore, system: SystemProbe(status: { SystemStatus() }, systemShortcuts: { [] }))
            newModel.update { $0.options.method = .vni }
            #expect(newModel.settings.options.method == .vni)
            (store, model) = (newStore, newModel)
        }
        #expect(store == nil)
        #expect(model == nil)
    }

    @Test func unusableShortcutsAreRefused() {
        let taken = Shortcut(keyCode: 49, modifiers: [.control, .option])
        let model = makeModel(systemShortcuts: [taken])
        #expect(model.setShortcut(Shortcut(keyCode: 0, modifiers: [.control]), at: \.toggleShortcut) == .notAllowed)
        #expect(model.setShortcut(.defaultFlip, at: \.toggleShortcut) == .sameAsOther)
        #expect(model.settings.toggleShortcut == .defaultToggle)
        #expect(model.setShortcut(taken, at: \.toggleShortcut) == nil)
        #expect(model.systemConflict(model.settings.toggleShortcut) == .usedBySystem)
        #expect(model.setShortcut(nil, at: \.flipShortcut) == nil)
        #expect(model.settings.flipShortcut == nil)
        #expect(model.systemConflict(nil) == nil)
    }

    @Test func carbonModifiers() {
        #expect(SystemProbe.modifiers(fromCarbon: controlKey | shiftKey) == [.control, .shift])
        #expect(SystemProbe.modifiers(fromCarbon: cmdKey | optionKey) == [.command, .option])
    }

    @Test func learnedWordsShowTheirResult() {
        let model = makeModel { $0.learnedWords = ["docs": .english, "theme": .vietnamese, "as": .vietnamese] }
        #expect(LearnedWord.list(model.settings).map(\.text) == ["á", "docs", "thêm"])
        #expect(LearnedWord.list(model.settings, search: "thê").map(\.keys) == ["theme"])
    }

    @Test func restoreExamplesComeFromTheEngine() {
        func text(_ restore: RestorePolicy) -> String { RestoreExplanation.text(for: EngineOptions(restore: restore)) }
        #expect(text(.full).hasSuffix("“data” giữ nguyên, “docs” giữ nguyên."))
        #expect(text(.illegalOnly).hasSuffix("“data” giữ nguyên, “docs” thành “dóc”."))
        #expect(text(.off).hasSuffix("“data” thành “dât”, “docs” thành “dóc”."))
    }

    @Test func theReportNamesNoWordsAndNoRules() {
        let model = makeModel(status: SystemStatus(secureInputHolder: .app("Terminal"), otherInputApps: ["OpenKey"])) {
            $0.learnedWords = ["secretword": .english]
            $0.deliveryPerApp = ["com.example.private": .off]
        }
        #expect(!model.report.contains("secretword"))
        #expect(!model.report.contains("com.example.private"))
        #expect(model.report.contains("Quy tắc ứng dụng: 1, từ đã học: 1"))
        #expect(model.report.contains("Terminal"))
    }

    /// Only reads. The answers depend on the Mac, so this checks that they can be read at all.
    @Test func theLiveProbeAnswers() {
        let status = SystemProbe.live.status()
        #expect(!StatusReport.text(status: status, settings: TypingSettings(), damagedKeys: []).isEmpty)
        #expect(!SystemProbe.live.systemShortcuts().isEmpty)
    }

    @Test func otherInputAppsAreKnownByName() {
        #expect(SystemProbe.isVietnameseInputApp("OpenKey"))
        #expect(SystemProbe.isVietnameseInputApp("GoTiengViet"))
        #expect(!SystemProbe.isVietnameseInputApp("VieTy"))
        #expect(!SystemProbe.isVietnameseInputApp("Keynote"))
    }
}
