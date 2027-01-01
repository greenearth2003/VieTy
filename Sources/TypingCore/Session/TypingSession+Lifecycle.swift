import Foundation
import VietEngine

/// The callbacks of IMKInputController. Any order of them is safe.
extension TypingSession {
    /// `activateServer`. Also called for the first key if macOS did not.
    public func activate(client: any TextClient) {
        if isActive { deactivate(client: client) }
        isActive = true
        let newApp = BundleID(client.bundleID)
        let absence = newApp == app ? suspendedAt.map { now - $0 } ?? .infinity : .infinity
        suspendedAt = nil
        if absence <= Self.resumeWindow, resumeWord() { return }
        app = newApp
        profile = hub.profiles.profile(for: app)
        forgetWord()
        // An app that is still catching up with what was typed before can report an outdated caret here too.
        caret = CaretTracker()
        if absence <= CaretTracker.longestDelay { caret.lose() }
        trust = FieldTrust()
        hub.applyRememberedLanguage(for: app)
        record(.activated(trust: trust.level))
    }

    private func resumeWord() -> Bool {
        switch state {
        case .direct(var word):
            word.check = .withWordStart
            state = .direct(word)
            return true
        case .dropped: return true
        case .none, .marked: return false
        }
    }

    /// `deactivateServer`. Never writes to the document except to keep a marked word, which would be lost.
    public func deactivate(client: any TextClient) {
        guard isActive else { return }
        if case .marked = state { commitMarkedWord(client: client) }
        switch state {
        case .direct, .dropped: break
        case .none, .marked: forgetWord()
        }
        isActive = false
        suspendedAt = now
    }

    /// `commitComposition`: a click outside the marked text, or the app wants the word to end.
    public func commitComposition(client: any TextClient) {
        if case .marked = state { commitMarkedWord(client: client) }
        forgetWord()
        leavePlace()
    }

    /// `inputControllerWillClose`, sleep and quit. Call it also when `resumeWindow` has passed after
    /// `deactivate`, so that no typed text stays in memory.
    public func forgetEverything() {
        forgetWord()
        caret = CaretTracker()
        trust = FieldTrust()
        // The time stays: a field that is active again within a second can still report an outdated caret.
        if isActive { suspendedAt = now }
        isActive = false
    }
}
