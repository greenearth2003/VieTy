import Foundation
import VietEngine

/// Types into one text client: one session and one engine per IMK controller.
/// The rules are in docs/architecture.md, sections 4 to 7.
public final class TypingSession {
    enum WordState {
        case none
        case direct(DirectWord)
        case marked
        /// A check failed. Letters and digits go to the app until something ends the word.
        case dropped
    }

    /// WebKit can deactivate a field for a moment right after an edit.
    public static let resumeWindow: TimeInterval = 0.25
    /// A field that takes longer to answer a question is not asked again.
    static let slowCall: TimeInterval = 0.1

    let hub: TypingHub
    var engine: Engine
    var state = WordState.none
    /// A direct word and the separator after it, while Backspace or the flip key can still reach it.
    var finishedWord: DirectWord?
    /// What the app was last told to show as marked text.
    var markedText = ""
    var caret = CaretTracker()
    var trust = FieldTrust()
    var app: BundleID?
    var profile = ClientProfile(.unknown)
    var isActive = false
    var suspendedAt: TimeInterval?
    private var lastKeyTime = -TimeInterval.infinity
    private var lastMouseDownCount: UInt64 = 0
    /// What was decided about Secure Input for the open word. nil while it is off.
    private var typingAllowedUnderSecureInput: Bool?

    public init(hub: TypingHub) {
        self.hub = hub
        engine = Engine(options: hub.settings.engineOptions, lexicon: hub.lexicon)
    }

    var hasOpenWord: Bool {
        switch state {
        case .direct, .marked: true
        case .none, .dropped: false
        }
    }

    /// The word being typed, for tests.
    var openText: String? { hasOpenWord ? engine.currentText : nil }

    // MARK: - Keys

    public func handle(_ key: KeyInput, client: any TextClient) -> KeyDisposition {
        if !isActive { activate(client: client) }

        if isOutOfBounds(client: client) {
            closeBeforeLeavingKeysAlone(client: client)
            return .returnedToApp
        }
        if hub.settings.toggleShortcut?.matches(key) == true {
            if !key.isRepeat { toggleLanguage(client: client) }
            return .handled
        }
        if hub.settings.language == .english {
            closeBeforeLeavingKeysAlone(client: client)
            return .returnedToApp
        }
        noticeClicksAndPauses()
        if hub.settings.flipShortcut?.matches(key) == true {
            if !key.isRepeat { flip(client: client) }
            return .handled
        }

        let route = KeyRoute(key)
        let isShortcut = !key.modifiers.isDisjoint(with: [.command, .control])
        if caret.wantsReport, !isShortcut, !startsWord(route) { learnCaret(client: client) }
        switch route {
        case .type(let character, let origin):
            return type(character, origin: origin, client: client)
        case .boundary(let character):
            return type(character, origin: .press, client: client)
        case .backspace:
            return backspace(client: client)
        case .newPlace(let character):
            endWord(at: character, client: client)
        case .leave:
            endWord(at: nil, client: client)
        case .abandon:
            abandonWord(client: client)
        }
        finishedWord = nil
        // Shortcuts such as Cmd+C must not wait for the app.
        if isShortcut { caret.loseIfUnknown() }
        leavePlace(asking: isShortcut ? nil : client)
        return .returnedToApp
    }

    /// A word asks for the caret itself when it starts.
    private func startsWord(_ route: KeyRoute) -> Bool {
        if case .none = state, case .type(let character, _) = route { return character.isWordKey }
        return hasOpenWord
    }

    /// Right after a pause the app's answer is reliable. Later it may be outdated, and nothing would show it.
    private func learnCaret(client: any TextClient) {
        guard mayWriteDirectly, let selection = readSelection(client) else { return }
        if selection.location != caret.expected {
            // The caret was moved, so it is not behind the finished word, whatever the text there looks like.
            finishedWord = nil
        }
        caret.takeReport(selection.location)
    }

    /// The caret goes somewhere else. Asking the app first tells an outdated report after that from a new one.
    func leavePlace(asking client: (any TextClient)? = nil) {
        if let client, mayWriteDirectly, let selection = readSelection(client) {
            let requirement = caret.requirement
            caret.leave(from: selection.location, now: now) {
                requirement.map { shows($0, before: selection.location, client: client) } ?? true
            }
        } else {
            caret.leave(from: nil, now: now)
        }
        trust.replacementCheck.giveUp()
    }

    private func toggleLanguage(client: any TextClient) {
        if hub.settings.language == .vietnamese {
            noticeClicksAndPauses()
            endWord(at: nil, client: client)
        }
        let language: Language = hub.settings.language == .vietnamese ? .english : .vietnamese
        hub.setLanguage(language, bundleID: app?.rawValue, reason: .shortcut)
    }

    private func noticeClicksAndPauses() {
        let time = now, mouseDownCount = hub.environment.mouseDownCount
        defer { (lastKeyTime, lastMouseDownCount) = (time, mouseDownCount) }
        let hasPaused = time - lastKeyTime > CaretTracker.longestDelay
        let hasClicked = mouseDownCount != lastMouseDownCount
        if hasPaused {
            // The click may be only a moment old, and then the app can still report the position before it.
            if hasClicked {
                caret.notePauseBeforeClick()
            } else if hasOpenWord {
                caret.notePauseInsideWord()
                if case .direct(var word) = state, word.check == .ifChanged {
                    word.check = .afterPause
                    state = .direct(word)
                }
            } else {
                caret.notePause()
            }
            if !trust.replacementCheck.isWaiting { caret.clearRequirement() }
        }
        if hasClicked { noticeClick() }
    }

    private func noticeClick() {
        // A click outside marked text ends it through `commitComposition`. Inside, the word goes on.
        if case .marked = state { return }
        engine.reset()
        state = .none
        finishedWord = nil
        leavePlace()
    }

    // MARK: - Keys that belong to the app

    /// Passwords, and apps that get every key, including VieTy's own shortcuts.
    private func isOutOfBounds(client: any TextClient) -> Bool {
        if PasswordPolicy.isSystemPrompt(app) { return true }
        if hub.environment.isSecureInputOn {
            // A click can lead to a password field while the word still seems to be open.
            let hasClicked = hub.environment.mouseDownCount != lastMouseDownCount
            if typingAllowedUnderSecureInput == nil || !hasOpenWord || hasClicked {
                let holder = hub.environment.secureInputHolder(forClient: app?.rawValue)
                typingAllowedUnderSecureInput = PasswordPolicy.allowsTyping(whileHeldBy: holder)
            }
            if typingAllowedUnderSecureInput == false { return true }
        } else {
            typingAllowedUnderSecureInput = nil
        }
        if hasOpenWord { return false }
        if let choice = userChoice { return choice == .off }
        return profile.start == .passThrough
    }

    private func closeBeforeLeavingKeysAlone(client: any TextClient) {
        if case .marked = state { commitMarkedWord(client: client) }
        forgetWord()
        // The app moves the caret now and can report it late, as after any other key.
        caret = CaretTracker()
        caret.lose()
        lastKeyTime = now
        trust.replacementCheck.giveUp()
    }

    // MARK: - Helpers

    var now: TimeInterval { hub.environment.now }

    var userChoice: DeliveryOverride? { app.flatMap { hub.settings.overrides[$0.rawValue] } }

    /// Forgets the words but not where the caret is.
    func forgetWord() {
        engine.reset()
        state = .none
        finishedWord = nil
        markedText = ""
    }

    func record(_ event: DiagnosticEvent) {
        hub.diagnostics.record(event, app: app, now: now)
    }

    func timed<Answer>(_ call: ClientCall, _ body: () -> Answer) -> Answer {
        let start = now
        let answer = body()
        let duration = now - start
        if duration > Self.slowCall {
            record(.slowClient(call: call, milliseconds: Int(duration * 1000)))
            if call.isRead { changeTrust(.slowAnswer) { $0.refuse() } }
        }
        return answer
    }

    func readSelection(_ client: any TextClient) -> NSRange? {
        guard let selection = timed(.selection, client.selection),
              selection.location != NSNotFound, selection.location >= 0, selection.length >= 0,
              selection.location < Int.max - selection.length else { return nil }
        return selection
    }

    /// Any text that does not have the length that was asked for counts as no answer.
    func readText(_ client: any TextClient, endingAt end: Int, length: Int) -> String? {
        guard length > 0, length <= end else { return nil }
        let range = NSRange(location: end - length, length: length)
        guard let text = timed(.text, { client.text(in: range) }), text.utf16.count == length else { return nil }
        return text
    }

    func changeTrust(_ reason: ProofResult, _ change: (inout FieldTrust) -> Void) {
        let old = trust.level
        change(&trust)
        if trust.level != old { record(.trustChanged(from: old, to: trust.level, reason)) }
    }
}
