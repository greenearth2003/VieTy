import Foundation
import Testing
@testable import TypingCore

@Suite struct PolicyTests {
    private func password(_ holder: SecureInputHolder, app: String = "com.apple.TextEdit") -> Typist {
        let typist = Typist(app: app)
        typist.environment.isSecureInputOn = true
        typist.environment.holder = holder
        return typist
    }

    @Test(arguments: [SecureInputHolder.clientApp, .unknown])
    func passwordsAreNotTouched(holder: SecureInputHolder) {
        for app in ["com.apple.TextEdit", "com.microsoft.Excel"] {
            let typist = password(holder, app: app)
            typist.type("maatj khaaur as⌫s ")
            #expect(typist.client.text == "maatj khaaur as ")
            #expect(typist.client.writes == 0)
            #expect(typist.client.reads == 0)
            #expect(typist.session.engine.currentKeys.isEmpty)
            #expect(typist.hub.diagnostics.counters.isEmpty)
        }
    }

    @Test func secureInputOfAnotherAppDoesNotMatter() {
        let typist = password(.otherApp)
        typist.type("vieetj nam ")
        #expect(typist.client.text == "việt nam ")
        #expect(typist.environment.holderQuestions == 2, "once per word, not per key")
    }

    @Test func secureInputThatStartsInsideAWordClosesIt() {
        let typist = Typist(app: "com.microsoft.Excel")
        typist.type("vieet")
        typist.environment.isSecureInputOn = true
        typist.environment.holder = .clientApp
        typist.type("j")
        #expect(!typist.client.hasMarkedText)
        #expect(typist.client.text == "vieetj")
        typist.environment.isSecureInputOn = false
        typist.type(" vieetj ")
        #expect(typist.client.text == "vieetj việt ")
    }

    /// A background app holds Secure Input, and then the user clicks into a password field of the app in use.
    @Test(arguments: ["com.apple.Safari", "com.microsoft.Excel"])
    func aClickAsksAgainWhoHoldsSecureInput(app: String) {
        let typist = Typist(before: "xin ", app: app)
        typist.environment.isSecureInputOn = true
        typist.environment.holder = .otherApp
        typist.type("a")
        typist.environment.holder = .clientApp
        typist.click(at: 0)
        typist.type("aas")
        #expect(typist.client.text == "aasxin a")
        #expect(typist.session.engine.currentKeys.isEmpty)
    }

    @Test(arguments: ["com.apple.loginwindow", "com.apple.SecurityAgent", "com.apple.LocalAuthenticationRemoteService"])
    func systemPasswordPromptsCannotBeOverridden(app: String) {
        var settings = SessionSettings()
        settings.overrides[app] = .withoutUnderline
        let typist = Typist(app: app, settings: settings)
        typist.type("aas ")
        #expect(typist.client.text == "aas ")
        #expect(typist.client.writes + typist.client.reads == 0)
    }

    @Test func helpersCountAsTheirApp() {
        let chrome = "/Applications/Google Chrome.app"
        #expect(SecureInputHolder(holderPath: chrome + "/Contents/Frameworks/Helper.app/Contents/MacOS/Helper",
                                  clientPath: chrome) == .clientApp)
        #expect(SecureInputHolder(holderPath: "/Applications/Google Chrome.app2/x", clientPath: chrome) == .otherApp)
        #expect(SecureInputHolder(holderPath: nil, clientPath: chrome) == .unknown)
        #expect(SecureInputHolder(holderPath: chrome, clientPath: "") == .unknown)
    }

    @Test func theWarningWaitsForABackgroundHolder() {
        var watch = SecureInputWatch()
        func update(_ now: TimeInterval, isOn: Bool = true, holder: String = "com.a", background: Bool = true) -> Bool {
            watch.update(isOn: isOn, holder: holder, holderIsInBackground: background, now: now)
        }
        #expect([update(0), update(29), update(30)] == [false, false, true])
        #expect([update(33, holder: "com.b"), update(60), update(63, holder: "com.b")] == [false, false, false])
        #expect([update(70, background: false), update(99), update(100), update(129)] == [false, false, false, true])
        #expect(!update(130, isOn: false))
    }

    @Test func remoteDesktopsGetEveryKey() {
        let typist = Typist(app: "com.philandro.anydesk")
        typist.type("vieetj ")
        #expect(typist.client.text == "vieetj ")
        #expect(typist.client.writes + typist.client.reads == 0)
    }

    /// Control+Shift+Z is Redo in many programs, and the other computer may use both for its own input method.
    @Test(arguments: ["com.philandro.anydesk", "com.apple.loginwindow", "org.example.off"])
    func appsThatVieTyLeavesAloneGetTheShortcutsToo(app: String) {
        var settings = SessionSettings()
        settings.overrides["org.example.off"] = .off
        let typist = Typist(app: app, settings: settings)
        #expect(typist.press(.flip) == .returnedToApp)
        #expect(typist.press(.toggle) == .returnedToApp)
        #expect(typist.hub.settings.language == .vietnamese)
    }

    @Test func passwordFieldsGetTheShortcutsToo() {
        let typist = password(.clientApp)
        #expect(typist.press(.flip) == .returnedToApp)
        #expect(typist.press(.toggle) == .returnedToApp)
        #expect(typist.hub.settings.language == .vietnamese)
        typist.environment.isSecureInputOn = false
        #expect(typist.press(.flip) == .handled)
        #expect(typist.press(.toggle) == .handled)
    }

    @Test func englishModeTakesOnlyTheLanguageShortcut() {
        let typist = Typist()
        typist.press(.toggle)
        #expect(typist.press(.flip) == .returnedToApp)
        #expect(typist.press(.toggle) == .handled)
        #expect(typist.hub.settings.language == .vietnamese)
    }

    @Test func englishModeLeavesEverythingAlone() {
        var settings = SessionSettings()
        settings.language = .english
        let typist = Typist(before: "x", app: "com.apple.TextEdit", settings: settings)
        typist.type("vieetj⌫⌫ as⏎→")
        #expect(typist.client.text == "xviee as\n")
        #expect(typist.client.writes + typist.client.reads == 0)
    }

    // MARK: Keys

    @Test func keysAreJudgedByTheirCharacters() {
        #expect(KeyRoute(KeyInput(keyCode: 20, characters: "#", modifiers: .shift)) == .type("#", .press))
        #expect(KeyRoute(KeyInput(keyCode: 20, characters: "3")) == .type("3", .press))
        #expect(KeyRoute(KeyInput(keyCode: 85, characters: "3", modifiers: .numericPad)) == .type("3", .keypad))
        #expect(KeyRoute(KeyInput(keyCode: 0, characters: "q")) == .type("q", .press))
        #expect(KeyRoute(KeyInput(keyCode: 0, characters: "a", isRepeat: true)) == .type("a", .autoRepeat))
    }

    @Test func keysThatEndAWord() {
        #expect(KeyRoute(KeyInput(keyCode: 36, characters: "\r", modifiers: .command)) == .newPlace("\n"))
        #expect(KeyRoute(KeyInput(keyCode: 76, characters: "\u{3}")) == .newPlace("\n"))
        #expect(KeyRoute(KeyInput(keyCode: 48, characters: "\u{19}", modifiers: .shift)) == .newPlace("\t"))
        #expect(KeyRoute(KeyInput(keyCode: 48, characters: "\t", modifiers: .control)) == .leave)
        #expect(KeyRoute(KeyInput(keyCode: 14, characters: "", modifiers: .option)) == .leave)
        #expect(KeyRoute(KeyInput(keyCode: 12, characters: "œ", modifiers: .option)) == .boundary("œ"))
        #expect(KeyRoute(KeyInput(keyCode: 0, characters: "a", modifiers: .option)) == .leave)
        #expect(KeyRoute(KeyInput(keyCode: 96, characters: "\u{F708}")) == .leave)
        #expect(KeyRoute(KeyInput(keyCode: 117, characters: "\u{F728}")) == .leave)
        #expect(KeyRoute(KeyInput(keyCode: 51, characters: "\u{7F}", modifiers: .command)) == .abandon)
        #expect(KeyRoute(KeyInput(keyCode: 6, characters: "z", modifiers: .control)) == .leave)
        #expect(KeyRoute(KeyInput(keyCode: 200, characters: nil)) == .leave)
    }

    // MARK: Diagnostics

    @Test func bundleIDsCannotCarryText() {
        for text in ["", "xin chào", "two words", "a\nb", String(repeating: "a", count: 256)] { #expect(BundleID(text) == nil) }
        #expect(BundleID("com.apple.TextEdit")?.rawValue == "com.apple.TextEdit")
    }

    @Test func eventsNeverContainWhatWasTyped() {
        let typist = Typist(before: "before ", app: "org.app")
        var log: [String] = []
        typist.hub.diagnostics.startDetails(now: typist.environment.now) { log.append("\($0?.rawValue ?? "-") \($1)") }
        typist.type("Zzyzx quyeenf 9137 docs ⇄⌫⌫ nghieeng⏎")
        #expect(!log.isEmpty)
        let all = log.joined().lowercased()
        for text in ["zzyzx", "quy", "9137", "docs", "nghi", "before"] { #expect(!all.contains(text)) }
    }

    @Test func detailsEndByThemselves() {
        let typist = Typist(before: "xin ", app: "org.app")
        var count = 0
        typist.hub.diagnostics.startDetails(now: typist.environment.now) { _, _ in count += 1 }
        typist.type("laf ")
        #expect(count > 0)
        typist.environment.now += Diagnostics.detailDuration
        count = 0
        typist.type("laf ")
        #expect(count == 0)
        #expect(typist.hub.diagnostics.counters[BundleID("org.app")]?.directWords == 2)
    }
}
