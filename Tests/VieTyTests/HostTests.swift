import AppKit
import InputMethodKit
import Testing
import TypingCore
import VietEngine
import VieTyShared
@testable import VieTy

@MainActor @Suite struct HostTests {
    // MARK: Shortcuts

    @Test func theShortcutSwitchesAtOnceAndSavesAfterwards() async throws {
        let typist = Typist(text: "xin ")
        typist.type("user")
        #expect(typist.toggle())
        #expect(typist.host.settings.mode == .english)
        #expect(typist.host.store.settings.mode == .vietnamese, "No key may wait for the disk")
        typist.type(" vieetj ")
        try await settle()
        #expect(typist.preferences.makeStore().settings.mode == .english)
        #expect(typist.toggle())
        typist.type("vieetj")
        #expect(typist.field.text == "xin user vieetj việt")
    }

    @Test func aFlippedWordIsLearnedAndSaved() async throws {
        let typist = Typist(text: "xin ")
        typist.type("test ")
        #expect(typist.flip())
        #expect(typist.field.text == "xin tét ")
        try await settle()
        #expect(typist.preferences.makeStore().settings.learnedWords == ["test": .vietnamese])
    }

    // MARK: Live settings

    @Test func aChangeInTheSettingsWindowAppliesToTheNextWord() {
        let typist = Typist(text: "xin ")
        let window = typist.preferences.makeStore()
        typist.type("vieetj ")
        window.update {
            $0.options.method = .vni
            $0.toggleShortcut = Shortcut(keyCode: 9, modifiers: [.control, .option])
        }
        typist.type("vie65t ")
        #expect(typist.field.text == "xin việt việt ")
        #expect(!typist.toggle())
        window.update { $0.mode = .english }
        typist.type("vie65t")
        #expect(typist.field.text == "xin việt việt vie65t")
    }

    @Test func aChangeFromTheWindowKeepsWhatIsNotSavedYet() async throws {
        let typist = Typist(text: "xin ")
        let window = typist.preferences.makeStore()
        _ = typist.toggle()
        window.update { $0.options.toneStyle = .modern }
        #expect(typist.host.hub.settings.language == .english)
        try await settle()
        let saved = typist.preferences.makeStore().settings
        #expect(saved.mode == .english)
        #expect(saved.options.toneStyle == .modern)
    }

    @Test func everySettingReachesTheSession() {
        var settings = TypingSettings()
        settings.options.restore = .off
        settings.mode = .english
        settings.remembersModePerApp = true
        settings.modePerApp.remember(.english, for: "a")
        settings.deliveryPerApp = ["a": .automatic, "b": .direct, "c": .marked, "d": .off]
        settings.learnedWords = ["docs": .english, "as": .vietnamese]
        settings.flipShortcut = nil
        let session = SessionSettings(settings)
        #expect(session.engineOptions == settings.options)
        #expect(session.language == .english)
        #expect(session.remembersLanguagePerApp)
        #expect(session.languagePerApp == ["a": .english])
        #expect(session.overrides == ["b": .withoutUnderline, "c": .withUnderline, "d": .off])
        #expect(session.learned == ["docs": .english, "as": .vietnamese])
        #expect(session.toggleShortcut == .controlShiftSpace)
        #expect(session.flipShortcut == nil)
    }

    // MARK: Detailed log

    /// A line per word or accent would carry the rhythm of typing.
    @Test func theDetailedLogIsWrittenInCountsAndNotWhileTyping() throws {
        let typist = Typist(text: "xin ")
        typist.type("vieetj ")
        #expect(typist.log.lines.isEmpty)
        #expect(typist.host.detailedLog.timer == nil)

        let window = typist.preferences.makeStore()
        window.update { $0.detailedLogUntil = Date().addingTimeInterval(600) }
        #expect(typist.log.lines.count == 1, "The totals so far")
        typist.log.lines = []
        typist.type("vieetj nam tieengs vieetj ")
        #expect(typist.log.lines.isEmpty)

        let timer = try #require(typist.host.detailedLog.timer)
        #expect(timer.timeInterval == 30)
        timer.fire()
        var words = 0, replacements = 0
        for line in typist.log.lines {
            #expect(line.app == "com.apple.TextEdit")
            guard case .count(let count, let event) = line.entry else { Issue.record("\(line)"); continue }
            if case .modeChosen = event { words += count }
            if case .replacement = event { replacements += count }
        }
        #expect(words == 4)
        #expect(replacements > 0)
        #expect(typist.log.lines.count < words + replacements, "Equal events share a line")

        typist.log.lines = []
        timer.fire()
        #expect(typist.log.lines.isEmpty, "Nothing is written twice")
        typist.type("vieetj ")
        window.update { $0.detailedLogUntil = nil }
        #expect(!typist.log.lines.isEmpty, "The rest is written at the end")
        #expect(!timer.isValid)
        typist.log.lines = []
        typist.type("vieetj ")
        #expect(typist.log.lines.isEmpty)
    }

    @Test func theDetailedLogKeepsTheLongestDuration() {
        var entries: [DiagnosticLog.Entry] = []
        let log = DetailedLog { entry, _ in entries.append(entry) }
        for duration in [20, 900, 40] { log.add(.replacement(.matched, microseconds: duration), app: nil) }
        log.add(.replacement(.stale, microseconds: 7), app: nil)
        log.stop()
        #expect(entries == [.count(3, .replacement(.matched, microseconds: 900)), .count(1, .replacement(.stale, microseconds: 7))])
    }

    @Test func aPeriodThatIsOverStartsNoLog() {
        let typist = Typist(text: "xin ")
        typist.preferences.makeStore().update { $0.detailedLogUntil = Date().addingTimeInterval(-1) }
        typist.type("vieetj ")
        #expect(typist.log.lines.isEmpty)
        #expect(typist.host.detailedLog.timer == nil)
    }

    // MARK: Modes per app

    @Test func comingBackToAnAppRestoresItsModeAndSaysSo() async throws {
        let editor = Typist(app: "com.apple.TextEdit")
        editor.host.store.update { $0.remembersModePerApp = true }
        var notices: [String] = []
        editor.host.onRememberedMode = { mode, app in notices.append("\(app) \(mode.rawValue)") }
        editor.activate()
        _ = editor.toggle()
        editor.deactivate()
        let notes = Typist(app: "com.apple.Notes", sharing: editor)
        notes.activate()
        notes.host.toggleMode()
        notes.deactivate()
        #expect(notices.isEmpty)
        editor.environment.now += 5
        editor.activate()
        #expect(notices == ["com.apple.TextEdit en"])
        try await settle()
        let saved = editor.preferences.makeStore().settings
        #expect(saved.mode == .english)
        #expect(saved.modePerApp["com.apple.TextEdit"] == .english)
        #expect(saved.modePerApp["com.apple.Notes"] == .vietnamese)
    }

    // MARK: Menu

    /// As IMK does it: by selector, with a dictionary as the sender.
    private func choose(_ title: String, _ typist: Typist) throws {
        let item = try #require(typist.controller.menu().items.first { $0.title == title })
        #expect(item.isEnabled)
        typist.controller.doCommand(by: item.action, command: [kIMKCommandMenuItemName as String: item])
    }

    private func checked(_ typist: Typist) -> [String] {
        typist.controller.menu().items.filter { $0.state == .on }.map(\.title)
    }

    @Test func theMenuShowsAndChangesTheState() async throws {
        let typist = Typist(app: "com.microsoft.Excel")
        #expect(checked(typist) == ["Tiếng Việt", "Telex"])
        typist.activate()
        #expect(checked(typist) == ["Tiếng Việt", "Telex", "Tự động"])
        typist.type("vieetj")
        try choose("Tiếng Anh", typist)
        #expect(typist.field.text == "việt")
        #expect(typist.field.marked.location == NSNotFound)
        try choose("VNI", typist)
        try choose("Không gạch chân", typist)
        #expect(checked(typist) == ["Tiếng Anh", "VNI", "Không gạch chân"])
        try await settle()
        let saved = typist.preferences.makeStore().settings
        #expect(saved.mode == .english)
        #expect(saved.options.method == .vni)
        #expect(saved.deliveryPerApp == ["com.microsoft.Excel": .direct])
        try choose("Tự động", typist)
        #expect(typist.preferences.makeStore().settings.deliveryPerApp.isEmpty)
    }

    @Test func theMenuTurnsVieTyOffInOneApp() throws {
        let typist = Typist(text: "xin ")
        typist.activate()
        try choose("Tắt VieTy trong ứng dụng này", typist)
        typist.type("vieetj")
        #expect(typist.field.text == "xin vieetj")
    }

    @Test func theMenuWarnsAboutSecureInput() {
        let typist = Typist()
        typist.host.secureInputWarning = SecureInputWarning.text(appName: "Terminal", path: "/System/Applications/Utilities/Terminal.app/x")
        let item = typist.controller.menu().items.first { $0.title.contains("Secure Input") }
        #expect(item?.title == "Có thể Terminal đang giữ Secure Input. Thoát Terminal để sửa.")
        #expect(item?.isEnabled == false)
    }
}
