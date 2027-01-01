# VieTy: macOS architecture

> **Read [field-results.md](field-results.md) first.** It holds results measured on the target Mac and overrides this document where they differ.

Status: design, 2027-01-01, revised after review. No input method has been installed or registered yet.

Target machine: macOS 27.3.1 arm64, Swift 6.1, Command Line Tools only, no signing identity.

This document covers everything around the engine: how keys arrive, how text reaches the app, packaging, settings, privacy and tests. Spelling rules belong to the engine and are only referenced here.

**Evidence tags**

| Tag | Meaning |
| --- | --- |
| **[V]** | Verified: read in the primary source, or checked on this Mac |
| **[R]** | Reported by another project; not reproduced here |
| **[I]** | Our inference |

---

## 1. Decisions in short

1. **VieTy is an InputMethodKit (IMK) input method.** No event tap, no synthetic keys, no Accessibility. It needs no privacy permission by design.
2. **Text is written directly, without an underline, when the field has proved it reports its text correctly.** Each change replaces only the letters that differ.
3. **Marked (underlined) text is the automatic fallback**, chosen per field, not only per app.
4. **Read before write.** VieTy replaces text only after confirming that the text before the caret is the word it wrote. On any doubt it leaves the document alone, and the rest of that word stays as typed. A missing accent is better than damaged text.
5. **One input source.** Telex, VNI and English are switched inside VieTy, never by switching macOS input sources.
6. **Two processes:** a small input method, and a separate Settings app that frees its memory when closed.
7. **No network, no record of typed text.** Diagnostics cannot carry text, by type.
8. **SwiftPM plus shell**, through the existing `scripts/swiftw`. A skeleton with this package layout built and ran its tests here **[V]**.

Two facts need a live install before feature work starts: that an ad-hoc signed build loads and types on 27.3.1, and how Chrome, Excel, Word and VS Code behave. See the gates in section 15.

---

## 2. Text delivery strategy

### 2.1 Options

| | A. Marked text | B. Direct insert with range | C. Event tap + fake Backspace | D. Accessibility editing |
| --- | --- | --- | --- | --- |
| Mechanism | `setMarkedText`, then `insertText` | `insertText(_:replacementRange:)` | Swallow the key, post Backspaces and Unicode | Set the AX selected text |
| Permission | None **[I]** | None **[I]** | Event posting; on 27.3 filed under "System & App Protection Override" **[R]** | Accessibility |
| Underline | Yes | No | No | No |
| Needs the app to report its text | No | Yes | No | Yes |
| Typical failure | Underline; some apps lose Space or Return | Stale or missing text reports | Races, freezes, silent stop | Fails in browsers and Electron **[R]** |

"None" for A and B is inferred from IMK's design. Gate G0 confirms it on 27.3.1.

### 2.2 Choice: B by default, A as fallback, C and D not used

The most common bug family in existing Vietnamese input methods comes from option C. Fake keys race with autocomplete, terminals, slow apps and remote desktops. VieTy removes that mechanism instead of tuning it.

| Bug class reported in other input methods | Response here | Remaining risk |
| --- | --- | --- |
| Address bar: `dd` gives `dđ`, `as` gives `aá` | One replacement covers the letters and the selected suggestion (4.4) | Two projects disagree on feasibility; gate G2 |
| Excel and Sheets: first letter lost | First letter of a word is a genuine key in proven fields | Excel unmeasured; starts on marked text |
| Dropped or reordered letters at speed | No fake keys, no sleeps on the key path | Apps that apply edits late; see 4.5 |
| Typing stops after sleep or screen lock | No event tap to lose | Secure Input held by another app (section 7) |
| Permission lost after an update | No permission to lose | None known |
| Slow Cmd+C and Cmd+V | Keys with Cmd pass with no client query, unless the open word must first be turned back into English (5.3) | One checked replacement in that case |
| Terminal programs swallow letters | Marked text: the shell receives only the finished word | Some terminals swallow the next Return |
| Wrong word edited after a click | Click counter, then text check (5.4) | Scripted caret moves rely on the text check alone |
| First word in a new field gets no marks | One session per IMK controller, reset on focus change | `deactivateServer` during typing (5.2) |
| Old keystrokes reappear after Backspace | The engine owns keys per visible letter, and every Backspace removes exactly one (4.4) | Engine tests |
| Doubled letters in password fields | Keys pass untouched under Secure Input (section 7) | Custom password fields |
| Per-app rules break other apps | Runtime proof first; rules match exact bundle IDs only | Table needs upkeep |
| Memory growth | Settings in its own process; soak test | To be measured |

### 2.3 What the user will still notice

- Some apps show an underline while a word is being typed. It cannot be hidden reliably: Chromium draws one by default **[V]**, and projects disagree on workarounds.
- In apps that are not yet proven, the first word typed into an empty field is underlined until it ends (4.3).
- Occasionally a word may miss its accent because the app gave an inconsistent answer. That is deliberate. The likeliest moments are fast typing in a slow Chromium page, above all just after Backspace.
- Within a second after Escape, an arrow, Return, a shortcut or an autocorrected word, one or a few words may be underlined even in a proven app, until VieTy can tell an up-to-date caret from an old one (4.5).
- After Backspace on a word shown as raw keys, the Vietnamese form returns with the next key, not at once.
- Undo may step back one replacement at a time **[R]**.

---

## 3. Processes, modules and bundle

### 3.1 Processes

| Process | Started by | Role |
| --- | --- | --- |
| `VieTy` | macOS, when the source is selected | IMK server, typing sessions, status item, Secure Input watcher |
| `VieTySettings` | The input menu | Settings, diagnostics and setup check. Quits when its window closes |

There is no login item, launch agent, helper daemon or updater.

### 3.2 Modules

```text
VietEngine        pure Swift, no Foundation, Swift 6 mode. Raw keys in, display text out
TypingCore        sessions, delivery, trust, profiles. Foundation only, no AppKit or IMK
VieTyShared    settings model, shared domain, Secure Input state
VieTy          executable: IMK shim, client adapter, status item, TIS commands
VieTySettings  executable: SwiftUI settings window
```

`TypingCore` never imports InputMethodKit. It talks to a `TextClient` protocol, so all delivery logic runs in tests against fake apps.

`Package.swift` (built and tested as a skeleton on this Mac **[V]**):

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VieTy",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "VietEngine"),
        .target(name: "TypingCore", dependencies: ["VietEngine"]),
        .target(name: "VieTyShared", dependencies: ["VietEngine"]),
        .executableTarget(
            name: "VieTy",
            dependencies: ["TypingCore", "VieTyShared"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.linkedFramework("InputMethodKit"), .linkedFramework("Carbon")]),
        .executableTarget(
            name: "VieTySettings",
            dependencies: ["VieTyShared"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "VietEngineTests",
            dependencies: ["VietEngine"],
            exclude: ["Fixtures/LexiconSnapshot.txt"]),
        .testTarget(name: "TypingCoreTests", dependencies: ["TypingCore"]),
        .testTarget(name: "VieTySharedTests", dependencies: ["VieTyShared"]),
        .testTarget(
            name: "VieTySettingsTests",
            dependencies: ["VieTySettings"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "VieTyTests",
            dependencies: ["VieTy"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
```

The two executables use Swift 5 language mode. IMK's Objective-C overrides are nonisolated; `MainActor.assumeIsolated` would type-check but would crash the keyboard if a callback ever arrived off the main thread. The libraries stay in Swift 6 mode.

**Toolchain.** Always build through `scripts/swiftw`. Plain `swift build` fails here because of stale files in the Command Line Tools. The wrapper works around them inside `.toolchain/` and changes nothing outside the project **[V]**. Earlier research called SwiftPM unusable here; the wrapper supersedes that.

### 3.3 Bundle layout

```text
VieTy.app/Contents/
  Info.plist
  MacOS/VieTy
  Helpers/VieTySettings.app/Contents/{Info.plist, MacOS/VieTySettings, Resources/}
  Resources/
    VieTy.icns          made with iconutil
    VieTyMenuVT.pdf     monochrome input menu icon
    ESDB-notice.txt    copyright notice of the English word list
```

There are no `.lproj` folders, because the interface has one language. The notice is there because one word list is generated from ESDB (formerly SCOWL); the others are our own.

There is no asset catalog, because `actool` needs full Xcode. If a SwiftPM target uses `resources:`, its generated bundle must be copied too; embedding word data as Swift source avoids that step.

---

## 4. Delivery in detail

### 4.1 Engine contract

The engine is `Engine` from `docs/engine-spec.md`, section 3. That document is the authority; this is the part `TypingCore` uses:

```swift
public struct Engine: Sendable {                  // value type: copying is a snapshot
    public init(options: EngineOptions, lexicon: any Lexicon)
    public var options: EngineOptions             // assigning calls reset()
    public var learned: [String: Verdict]         // lower-case raw keys -> .english or .vietnamese
    public var isComposing: Bool { get }
    public var currentText: String { get }        // what must be on screen for this word. NFC
    public mutating func handle(_ c: Character, origin: KeyOrigin = .press) -> EngineOutput
    public mutating func backspace() -> EngineOutput
    public mutating func toggleRaw() -> EngineOutput     // raw <-> Vietnamese
    public mutating func commit() -> EngineOutput        // end the word without a character
    public mutating func reset()                         // forget, change nothing
}
// EngineOutput: edit, key (.consume or .passThrough), committed (the finished word)
// KeyOrigin:    .press, .autoRepeat (held key), .keypad
```

Rules between the two sides:

- The engine never knows about apps, ranges or modes. `TypingCore` never knows spelling, and never decides what a digit means.
- `TypingCore` keeps `shown`, the text it believes is on screen. It writes the difference between `shown` and the engine's text, not the engine's `edit`, because in direct mode the app itself performs Backspace. Every action makes `shown` equal the engine's text, or drops the word. The one delay allowed is a tone that must move after Backspace; it is written with the next change.
- The engine's text while a word is open is `currentText`. When a word ends it is `committed.text`.
- **Backspace contract:** `currentText` gets exactly one character shorter at every Backspace inside a word. So `shown` and `currentText` always have the same length. If they ever differ, the word is dropped.
- Text is always NFC. Vietnamese letters are then one UTF-16 unit each, so adding a tone does not change length.
- The engine keeps the language context itself. It is memory-only.

### 4.2 Client protocol

```swift
public protocol TextClient: AnyObject {
    var bundleID: String? { get }
    var supportsDocumentAccess: Bool { get }              // TSM property 'dapy'
    func selection() -> NSRange?                          // nil for NSNotFound
    func text(in range: NSRange) -> String?               // nil unless the actual range matches
    func insert(_ text: String, replacing range: NSRange?)   // nil = at the caret
    func setMarked(_ text: String)                        // caret at the end
}
```

`IMKClientAdapter` is the only type that touches `IMKTextInput`. It reads with `attributedSubstring(from:)`, the call measured in `field-results.md`. That call does not report the actual range, so an answer of another length counts as nil. The session times each call and reports slow ones (5.6), so that the rule can be tested.

### 4.3 Modes and trust

Each word has one mode, chosen at its first letter and kept to its end. A word never changes from marked to direct.

| Mode | When |
| --- | --- |
| `raw` | English mode, pass-through app, password, or the rest of a dropped word (4.4). Every key is returned to the app |
| `direct` | Trust is `proven` and the caret has settled (4.5) |
| `marked` | Trust is `unknown` or `refused`, the caret has not settled, or the user forced it |

Trust is held per activation. Proof is also remembered per bundle ID while the process runs. It is not saved to disk, so a wrong verdict heals itself.

| Situation | Result |
| --- | --- |
| No document access, or the caret is `NSNotFound` | `refused` |
| Text before the caret is readable at the start of a word | `proven` |
| Caret at 0, so nothing can be read | The whole word is marked. The start of the next word can read text before the caret, and that proves the field. Later words at caret 0, such as the next chat message, are then direct |
| Field reports `{0,1}` or `{1,0}` with a placeholder, as Google Docs does **[R]** | Suspect: this word is marked. Same answer at the next word: `refused` |
| A replacement finds no caret | `refused` until the next activation |
| Two replacement checks in a row fail | `refused` until the next activation |
| Four failed proofs in one activation | `refused`, and stop asking |

**Why the first word is not promoted halfway.** While marked text is active, an insertion without a range replaces all of it: with `a` marked, inserting `n` leaves `n`, not `an`. This was checked here with an `NSTextView` **[V]**, and Chromium's source has the same rule **[V]**. Inserting the whole word instead would work on screen. But in Chromium's source the cached caret keeps counting from the start of the old marked text after such an insertion **[V]**, apparently until the page answers **[I]**, so the next checks in that word would fail when typing fast. One underlined word is the smaller cost.

The idea of proving a client by reading back is described publicly by the Funput project (MIT). VieTy writes its own implementation.

Limit: reading correctly does not prove that the app honours a replacement range. An app that reads well but ignores ranges will show one wrong word. After each first replacement in an activation, the next key checks the result. The bundle ID is marked `refused` for the life of the process if the app shows the old text followed by the inserted one, or if the replacement has not shown up after a second. Any other failure can have other causes and only drops the word.

### 4.4 Direct mode

**Adding letters.** When the engine's text only grows at the end:

- If a word is being started and the engine's text is exactly the character typed: return `false`. The app receives a genuine key, which Google Sheets in Safari needs **[R]**. If the text differs, as with `standaloneW` where `w` shows `ư`, insert the text and return `true`. Such a first letter is not a genuine key, so the cell apps in 2.2 may lose it; the option is off by default, and Settings says so.
- Later letters: `insert(new letters, replacing: nil)` and return `true`. Two projects found that mixing pass-through and insertion inside a word reorders letters at speed **[R]**.

**Changing letters.** When earlier letters change:

```text
sel    = client.selection()                          nil -> refuse the client
view   = the view (4.5) equal to the text just before sel.location
none                                                 -> drop the word
caret  = sel.location - (len(view) - len(shown))     where the caret really is
common = length of the shared prefix of shown and new
range  = from (caret - (len(shown) - common)) to (caret + sel.length)
client.insert(new without the shared prefix, replacing: range)
```

- VieTy counts where the caret must be (4.5). The reported caret may differ from that only by the difference in length between `shown` and the view that was found; otherwise the word is dropped. Without this, a short word matches old text elsewhere by chance. Apps that renumber their positions between keys, as Cursor does **[R]**, therefore fall back to marked text.
- `sel.length` covers an inline suggestion, which starts at the caret in address bars and Excel. In the VS Code family a non-empty selection drops the word instead, since a false selection has been seen there **[R]**.
- Nothing else to the right of the caret is ever touched.

**Dropping a word** leaves the document as it is and resets the engine. The current key and all following letters and digits are returned to the app untouched, until a boundary key, a click, navigation or a focus change. They must not start a new word: after a drop in `nguyeenx`, the tail `enx` would be composed alone into `ẽn`. Backspace passes and does not end this state.

**Backspace is always returned to the app.** Chromium forwards the real key to the page after the input method handles it **[V]**, so rewriting text on Backspace would delete twice **[R]**. Before returning it, VieTy reads the selection once:

- Selection not empty: the app will delete only the suggestion, so the word is unchanged.
- Selection empty: call `backspace()` and ignore its `edit`. `shown` loses its last letter, as the app does. Both sides are then the same length (4.1). If a tone should now move, the next key writes it through the checked path.

Examples: `text`, Backspace x3, `o` gives `to`. `server`, Backspace x4, `t` gives `set`. `tieesngw`, Backspace x6, `m` gives `tim`.

**Ending a word.** On Space, punctuation, Return or Tab, call `handle(character)` and take `committed.text`. On Escape, arrows and shortcuts, call `commit()`. If the result differs from `shown`, do one checked replacement. Then return `false` so the app gets the real key. In Chromium the replacement goes to the page immediately and the key follows, so the order is correct **[V]** for the browser side.

For Escape, arrows and shortcuts a non-empty selection means no replacement: the key may accept or dismiss a suggestion, which must survive.

Within one key event, never issue an insertion at the caret before a ranged one: Chromium buffers the first and sends the second immediately **[V]**.

### 4.5 Stale answers

After a ranged replacement, Chromium's cached text and caret stay old until the page answers. After an insertion at the caret, the cache is updated at once **[V]**. Funput measured one Electron app still stale after 516 ms **[R]**, so waiting is not a solution.

**Views.** VieTy keeps the set of texts the app could still be showing for the current word. Each view has its own length:

| Our action | Effect on the set of views |
| --- | --- |
| Insert a letter at the caret | Append the letter to every view |
| Ranged replacement | Add the new text, keep older views |
| Backspace passed to the app | Add `shown` without its last letter, keep older views |
| Word reopened by Backspace (4.7) | `shown`, and `shown` with the separator |
| Click, navigation, focus change | Close the word |

Backspace needs the older views. In Chromium only insertions at the caret change the cached text at once; a Backspace appears when the page answers **[V]**, read in the source but not run in Chrome. Until then the reported caret is one too far right.

Example: `tie` + `e` gives `tiê`; then `n`. The app may report `tiên` or `tien`. Both are accepted, and the next tone is applied to `tiên`. With Backspace after `tiên`, the app may still report `tiên`. That view is one longer than `shown`, so the real caret is one to the left of the reported one, and `s` replaces the `ê` correctly.

The caret count below says how long the view must be, so views of other lengths never count. After a word was left and became current again (4.7, 5.2), the character before the view must also not be a letter or digit. A word typed directly onto older letters is therefore dropped in that case, which changes nothing on screen. A stale view is never combined with a selected suggestion.

**Settled caret.** Views protect one word. The next word needs a check too: if the cached caret is still wrong when it starts, its first letter matches the text before the caret, but the range is off and would hit text outside the word. So VieTy counts the caret position through all its own insertions and the keys it returns. When the next word starts:

- the reported caret equals the count, and after a marked word the text before the caret is that word and what was typed after it: settled;
- otherwise the word is marked. Marked text needs no positions, so it is safe;
- one second without a key makes the count unknown, and the next report is taken as it is. The slowest stale answer reported is 516 ms;
- after Return, navigation, a shortcut, a click, or keys that VieTy left alone (English mode, a password) the new position is not known. The caret is read once before Return and navigation. The next word is direct only if the app was up to date before, and the report is outside every place where the caret has been within the last second;
- an underlined word that Backspace empties leaves no text to look for. If the position was not known either, the count is lost;
- if the app reports anything that fits neither the count nor a view, or the same field is activated again within a second, the count is lost. Every word is then marked until a pause of one second;
- a wrong position at the start of a marked word is accepted at its end, if the app then shows exactly this word behind that position. This recovers quickly from an autocorrected word or a cleared chat field.

This was tried in a small simulation of Chromium's cache with the reference engine, 40,000 random sessions of six words per case **[I]**:

| Page answers | Sessions damaged, with the settled-caret check | Without it |
| --- | --- | --- |
| At once | 0, and no word dropped | 0 |
| After about 3 keys | 21 | 7,708 |
| After about 8 keys | 154 | 17,273 |
| Late, one change at a time | 485 | 2,535 |

The last three rows are deliberately much slower than a normal page. The remaining cases are short words that match old text by chance. This is a model of the source, not a measurement of Chrome. The rules above are stricter than the ones simulated there; results with the real code are in 13.2.

Not covered: a page that answers slowly while a script changes its text or moves its caret, or while the user clicks at a moment when the count is unknown or lost. Nothing VieTy can see differs then. Case M in 14.1 looks for it.

### 4.6 Marked mode

- The whole word is marked text. All keys that edit it, including Backspace, return `true`.
- Ending a word inserts `committed.text` once, with no range, which replaces the marked text. The ending key is then returned to the app. This is always the final text, with English restored, whatever ended the word: `user` then Cmd+A inserts `user`, not `ủe`. A click or focus loss does the same, because a marked word must be written anyway.
- In terminal profiles, Space is inserted together with the word and the key is consumed. Several frameworks swallow a Space that follows a commit **[R]**.
- Return is never consumed. Ghostty and Warp are reported to swallow it after a marked word **[R]**; the user must press it twice. VieTy cannot fix this.

### 4.7 Reopening the previous word

For `tháy`, Space, Backspace, `a` to give `thấy`:

- After one separator, the finished engine value is kept in memory until the next other key.
- Backspace passes to the app and the word becomes current again, marked "must verify". Both the text with and without the separator are accepted views (4.5).
- The next key that changes the word checks the text before the caret, and that the character before it is not a letter.
- This works in direct mode only. It is off for marked words.

---

## 5. Controller and key handling

### 5.1 The IMK shim

```swift
@objc(VieTyInputController)
final class VieTyInputController: IMKInputController {
    private let session = TypingSession()

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.rawValue)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, event.type == .keyDown,
              let c = (sender as? (any IMKTextInput & NSObjectProtocol)) ?? client()
        else { return false }
        return session.handle(KeyInput(event), client: IMKClientAdapter(c)) == .handled
    }
}
```

- `@objc(...)` with an explicit name makes the class resolve through `NSClassFromString`, checked on a signed scratch bundle **[V]**. `main.swift` asserts this at launch.
- `main.swift` handles command-line flags first (section 10). Otherwise it creates `IMKServer(name:bundleIdentifier:)` from the plist values, then runs `NSApplication`.
- Only `keyDown` is requested. With the default mask, IMK then sends `commitComposition` when the user clicks outside the marked text **[V]**. It does not insert anything itself: our `commitComposition` must insert the word, or it is lost (5.2).

### 5.2 Lifecycle

| Callback | Action |
| --- | --- |
| Created | Empty session. No client calls |
| `activateServer` | Reset trust for this activation, apply per-app language, re-check Secure Input |
| First key without `activateServer` | Same setup. Missing activation after a reinstall is reported **[R]** |
| `commitComposition` | Marked word: insert `committed.text` once. Direct word: close it with no write |
| `deactivateServer` | Marked word: insert `committed.text` if still open. Direct word: suspend |
| Same controller active again within 250 ms | Resume the suspended word, with verification required. WebKit can deactivate 10-20 ms after an edit **[R]** |
| `inputControllerWillClose`, or 250 ms after `deactivateServer` | Drop all state, through `forgetEverything()`. The host needs a timer for the second case. Only the time of leaving is kept, so that a caret reported within a second is still distrusted (4.5) |
| Sleep, or another user takes over | Insert a marked word, then `forgetEverything()` |

Each controller owns one session and one engine value. No word state is shared between controllers, and the frontmost app is never consulted. Spotlight and launchers are not the frontmost app.

In direct mode, closing a word because of a click, focus loss or deactivation never writes to the document: the caret may already be elsewhere. So a half-converted `ủe` can stay there. English is restored only on a real key that ends the word, including Escape, arrows and shortcuts (5.3).

### 5.3 What each key does

Checked in this order:

| # | Key | Action | Returned to app |
| --- | --- | --- | --- |
| 1 | Any key in a pass-through app, an app the user turned off, or a password (section 7) | Nothing, also for both shortcuts | Yes |
| 2a | Language toggle | Perform it | No |
| 2b | Any other key in English mode, the flip shortcut included | Nothing | Yes |
| 2c | Flip shortcut | Perform it | No |
| 3 | Cmd or Ctrl with any key except Return | `commit()`; write only if the text changes (4.4). Cmd+Z and Cmd+Backspace: `reset()`, no write, but insert a marked word first | Yes |
| 4 | Arrows, Home, End, Page keys, Esc, forward Delete, function keys | `commit()`; write only if the text changes (4.4) | Yes |
| 5 | Return, Enter, Tab, with or without modifiers | End the word (4.4) | Yes |
| 6 | Backspace | 4.4, 4.6 or 4.7 | Direct: yes. Marked: no |
| 7 | Option or Option+Shift combinations, dead keys | End the word | Yes |
| 8 | Auto-repeated letter or digit | `handle(c, origin: .autoRepeat)`, which types the letter itself and never an accent | 4.4 or 4.6 |
| 9 | Letter, or any digit, in Telex and VNI | `handle(c)`, or `origin: .keypad` for keypad digits. The engine decides: `.consume` is part of the word, `.passThrough` ends it | 4.4 or 4.6; a digit that ends the word: yes |
| 10 | Space, punctuation, anything else | `handle(c)` ends the word | Yes, except 4.6 |

- Row 1 comes before the shortcuts because Ctrl+Shift+Z is Redo in many programs, and a remote computer may use both shortcuts for its own input method. The language can still be changed there from the menu or the status item.
- Keys are judged by `event.characters`, never by key code, so AZERTY, QWERTZ and U.S. International work. Key codes are used only for non-character keys. `Shift+3` is `#`, not a tone.
- Case comes from `event.characters`, which already includes Shift and Caps Lock.
- Option+Backspace and Cmd+Backspace delete more than one letter, so they close the word with `reset()` and pass.
- Row 3 reads the client only when `commit()` changes the word. Rows 4 and 5 also read the caret once (4.5). For `data` then Down arrow that is one checked replacement, `dât` to `data`, and then the arrow. Cmd+Z never writes first, or it would only undo our own correction.
- Digits matter in Telex too: `sha256sex` and `utf8mas` stay whole only because the engine sees their digits.
- Apps may run a menu shortcut such as Cmd+C before any input method sees the key **[I]**. Then VieTy cannot correct the word first. Gate G1 checks this.
- Whether Ctrl combinations reach `handle` in every app is unconfirmed; gate G1.

### 5.4 Mouse clicks

In direct mode there is no marked text, so IMK does not report clicks. At the start of each key while a word is open, VieTy compares `CGEventSource.counterForEventType` for left and right mouse-down with the value saved after the previous key. If it changed, the word is closed, and the current key starts a new one.

Checked here: the counter is readable with no Input Monitoring or event-posting access, and costs about 50 microseconds per call **[V]**. It counts clicks only and observes no content.

A click that lands while a field is stale, or a caret moved by a script, is caught by the text check in 4.4.

### 5.5 Selections and app switching

- **Typing over a selection.** The first letter is a genuine key, so the app replaces the selection. In marked mode, marked text replaces it.
- **Cmd+A, Shift+arrows.** Rows 3 and 4 end the word, then pass the key.
- **App switch, tab switch, window switch.** `deactivateServer` handles it. If the app never sends one, the text check protects the new field.
- **Paste, undo, drag.** Commands close the word. Drag is a click.
- **Floating panels and save dialogs.** They have their own bundle IDs and sessions. Rules use the client's ID.

### 5.6 Dead, slow or odd clients

- Missing event, sender or client: return `false`.
- Any answer that is `nil`, out of range or the wrong length counts as "unknown", never as a match.
- IMK calls are synchronous and cannot be cancelled from our side. If a read takes more than 100 ms, the field uses marked text, which needs no reads, until the next activation.
- One process serves every app, so a frozen app could delay typing elsewhere **[I]**. Gate G5 measures this.
- No sleeps, retries with delay, file access or defaults reads happen on the key path.

---

## 6. Per-app profiles

### 6.1 How a strategy is chosen

Highest priority first:

1. Password rule (section 7). Cannot be overridden.
2. User override for this exact bundle ID.
3. Built-in profile for this exact bundle ID.
4. Runtime proof (4.3).

Patterns are not allowed, with one exception: `com.apple.Safari.WebApp.` followed by an ID, because each Safari web app gets its own. Window titles and URLs are never used: a title rule in another project broke unrelated documents **[R]**.

```swift
struct ClientProfile {
    var start: Start               // .proven, .unknown, .marked, .passThrough
    var proveEveryWord = false     // editor and terminal share one bundle ID
    var coverSuggestion = true     // include the selection after the caret
    var joinSpace = false          // marked mode: commit "word " in one call
}
```

### 6.2 Initial table

IDs marked * were read from apps on this Mac **[V]**. Behaviour comes from other projects **[R]** until the checklist in section 14 is run.

| Apps | Profile | Reason |
| --- | --- | --- |
| `com.apple.TextEdit`*, `com.apple.Notes`*, `com.apple.mail`*, `com.apple.MobileSMS`*, `com.apple.Safari`*, Pages, Keynote, Numbers* | proven | Reported correct |
| `com.apple.Spotlight`*, `com.apple.campo`* | proven, cover suggestion | Spotlight on 27 reports `com.apple.campo` |
| `com.google.Chrome`*, other Chromium browsers | unknown, cover suggestion | Docs, Figma and normal fields share one ID |
| `com.microsoft.Word`*, `com.microsoft.Powerpoint`*, `com.microsoft.Outlook`* | unknown | Body text has no measured result |
| `com.microsoft.Excel`* | marked until G3 | Highest risk. Excel draws its own thick underline |
| `com.microsoft.VSCode`* | marked until G4, prove every word, no suggestion cover | Direct replacement did not show up (`field-results.md`). The terminal and editor share one ID |
| Cursor | not in the table yet, so unknown | ID not confirmed |
| `com.vng.zalo`*, `com.anthropic.claudefordesktop`*, `com.postmanlabs.mac`*, Slack, Discord, Notion | unknown | Projects disagree on direct insertion |
| `com.apple.Terminal`*, iTerm2, Ghostty, Warp, Kitty | marked, join Space | Direct insertion is unreliable in terminals |
| `com.philandro.anydesk`*, RustDesk, Parallels Desktop, Microsoft remote desktop | pass-through | They forward physical keys. VMware is not in the table yet, because its ID is not confirmed |
| `com.apple.ScreenContinuity`* (iPhone Mirroring) | unknown | One project reports direct insertion works |
| `com.apple.loginwindow`*, `com.apple.SecurityAgent`, `LocalAuthenticationRemoteService` | always raw, fixed | System password prompts |
| `org.jkiss.dbeaver.core.product`*, `org.flameshot.Flameshot`*, everything else | unknown | No data, or known toolkit faults |

Full IDs for apps not installed here must be confirmed before they enter the table.

With "prove every word", a word goes direct only if some text before the caret is readable at its start. A terminal's hidden field is normally empty, so it stays marked **[I]**. Words at the very start of a document are then also underlined.

### 6.3 User override

The input menu shows the current app and four choices: Automatic, Without underline, With underline, Off in this app. "Without underline" skips the proof, never the read-before-write check. Overrides take effect from the next word.

---

## 7. Secure Input and passwords

What is known:

- `IsSecureEventInputEnabled()` is true when **any** process has enabled it, per the header **[V]**. It does not mean the current field is a password.
- Current Chromium gives the input method no context in password fields **[V]**, so VieTy is not called there. Fields a site only styles as passwords are not covered.
- While Secure Input is on, a third-party input method already selected keeps working, but it can be newly selected only if installed root-owned in `/Library/Input Methods` **[R]**.
- Projects disagree on whether macOS leaves a third-party source active in native password fields.

Rules on each key:

```text
system password prompt (6.2)                     -> raw
Secure Input off                                 -> normal
on, holder is the client app or is unknown       -> raw
on, holder is clearly another process            -> normal
```

- The holder is `kCGSSessionSecureInputPID` inside `IOConsoleUsers` in the I/O Registry. Reading the property took about 0.2 ms here **[V]**. The key was absent because nothing held Secure Input, so its value is unconfirmed.
- The holder is looked up only while Secure Input is on, at the start of each word and after a click, which may have led to a password field. Helper processes are matched to their app by bundle path.
- In `raw`, nothing is buffered, composed or logged, and no state is stored that could stay stuck.

**When another app holds it too long.** The input method checks every 3 seconds while its source is in use. After 30 seconds held by a background app, the status item shows "Secure Input is probably held by X. Quit X to fix it." The word "probably" is deliberate: reported holders can be wrong. VieTy cannot release it, and does not reselect itself automatically (8.3).

---

## 8. Info.plist

### 8.1 Input method

Validated with `plutil`, and signed and run as a scratch bundle **[V]**. Not yet registered with macOS.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>VieTy</string>
  <key>CFBundleIdentifier</key><string>org.viety.inputmethod.VieTy</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>VieTy</string>
  <key>CFBundleDisplayName</key><string>VieTy</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
  <key>CFBundleIconFile</key><string>VieTy</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSSupportsAutomaticTermination</key><false/>
  <key>NSSupportsSuddenTermination</key><false/>
  <key>InputMethodConnectionName</key><string>org.viety.inputmethod.VieTy_Connection</string>
  <key>InputMethodServerControllerClass</key><string>VieTyInputController</string>
  <key>TISInputSourceID</key><string>org.viety.inputmethod.VieTy</string>
  <key>TISIntendedLanguage</key><string>vi</string>
  <key>tsInputMethodCharacterRepertoireKey</key><array><string>Latn</string></array>
  <key>tsInputMethodIconFileKey</key><string>VieTyMenuVT.pdf</string>
</dict>
</plist>
```

| Key | Why |
| --- | --- |
| `CFBundleIdentifier` | Must contain `.inputmethod.` or macOS does not list it **[R]** |
| `InputMethodConnectionName` | Must be `<bundle id>_Connection`; sandboxed apps received nothing with other names **[R]** |
| `InputMethodServerControllerClass` | Same name as in `@objc(...)` |
| `TISInputSourceID` | Equal to the bundle ID, as the header recommends **[V]** |
| `LSUIElement` | No Dock icon. `LSBackgroundOnly` must stay absent |
| `tsInputMethodCharacterRepertoireKey` | Spelling used by working projects. Apple's own plist uses `tsInputMethodCharacterRepertoire` **[V]**. G0 checks the effect |
| `ComponentInputModeDict` | Left out on purpose: modes add enabling steps that are known to fail |
| `TICapsLockLanguageSwitchCapable` | Left out of version 1 |

**Identifiers are permanent.** The bundle ID, source ID, connection name and install folder must not change after the first install. `org.viety` is a placeholder prefix; nobody has confirmed ownership of that domain. Confirm or replace it before G0.

**ASCII capability.** Apple's Vietnamese modes report as ASCII-capable here **[V]**. That may keep a source available in fields limited to Latin input, but one app framework skipped composition because of it **[R]**. G0 records what macOS reports for VieTy; `Latn` stays unless a test shows harm.

### 8.2 Settings app

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>vi</string>
  <key>CFBundleLocalizations</key><array><string>vi</string></array>
  <key>CFBundleExecutable</key><string>VieTySettings</string>
  <key>CFBundleIdentifier</key><string>org.viety.settings</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>VieTy Settings</string>
  <key>CFBundleDisplayName</key><string>Cài đặt VieTy</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleIconFile</key><string>VieTy</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
```

The file is `Resources/VieTySettings-Info.plist`. Its region is `vi` so that VoiceOver and the system panels use Vietnamese, like the window.

The build script writes the version from the `VERSION` file and a build number made from the date into both plists. A test checks that IDs, connection name, class name and icon files match the code.

### 8.3 Why VieTy never switches input sources

Calling `TISSelectInputSource` from another process can leave an input method selected but inactive **[R]**, and source changes while focused can freeze Chromium apps for 15-30 s on macOS 26 **[R]**. Vietnamese and English are therefore modes inside VieTy. First-time selection is done by the user in the menu bar.

---

## 9. Settings, menu and language switching

### 9.1 Storage

Settings live in the preferences domain `org.viety.shared`, which is neither app's own ID, so both processes can open it with `UserDefaults(suiteName:)`. They are outside the bundle and survive updates.

| Key | Default | Notes |
| --- | --- | --- |
| `schemaVersion` | 1 | Migrations run forward only. Unknown keys are kept |
| `method` | `telex` | `telex` or `vni` |
| `standaloneW` | off | The user's current Simple Telex leaves a lone `w` alone. When on, a first `w` is not a genuine key (4.4) |
| `informalOnsets` | off | Accepts `z` and `dz`, as in `zậy` |
| `toneStyle` | `traditional` | `hòa` or `hoà` |
| `restore` | `full` | The engine's `RestorePolicy`. `full`: restore English words. `illegalOnly`: restore only what cannot be Vietnamese (`data`). `off`: never (`dât`) |
| `language` | `vi` | Global mode |
| `rememberPerApp` | off | |
| `perAppLanguage` | empty | Newest 200 apps, newest first: a list of `{app, language}`, since a dictionary has no order |
| `appOverrides` | empty | Bundle ID to delivery choice |
| `toggleShortcut` | Ctrl+Shift+Space | `{keyCode, modifiers}`, or `none` when removed. Must hold Control and one more modifier |
| `flipShortcut` | Ctrl+Shift+Z | Same form |
| `learnedWords` | empty | Dictionary from lower-case raw keys to `english` or `vietnamese`, for example `docs` to `english`. Written only when the user flips a finished word (section 11). Loaded into `Engine.learned`; other values are ignored |
| `showStatusItem` | on | |
| `detailedLogUntil` | none | Date at which the detailed log ends (section 12) |

The input method loads settings into memory at launch and on change. Settings posts a distributed notification with no content after saving. A missing or damaged value falls back to its default, and never stops typing.

### 9.2 Input menu

`menu()` returns a menu built from the current state:

```text
Vietnamese                     checked when active
English
---
Telex / VNI
---
In <current app>               a title
  Automatic
  Without underline
  With underline
  Off in this app
Secure Input is probably held by <app>      only when true
---
Settings...
```

The texts are in Vietnamese. The menu has no submenu, because another process draws it and nobody has checked submenus there **[I]**. IMK delivers menu actions through `doCommandBySelector:commandDictionary:`; the sender is a dictionary, not the menu item **[V]**.

### 9.3 Status item

With a single input source the system menu icon cannot show the mode. The input method therefore adds a small `VI` / `EN` status item while its source is selected. The logo stays `VT`. Clicking it toggles the mode. It can be turned off in Settings.

### 9.4 Quick toggle

- **Default: Ctrl+Shift+Space.** Ctrl+Space and Ctrl+Option+Space are the system's own source shortcuts on this Mac **[V]**, and Ctrl+Space is reported to revert by itself on 26.5.2 **[R]**.
- Toggling mid-word closes the word first.
- **Modifier-only shortcuts are not in version 1.** They would need `flagsChanged`, which turns off IMK's automatic commit on click, and they misfire inside larger shortcuts. If added later: act only when all modifiers are released, nothing else was pressed, and the press was short.
- **Flip (Ctrl+Shift+Z)** swaps the current or just-finished word between raw keys and Vietnamese. Esc is not used, because Vim and dialogs need it.

### 9.5 Per-app memory

Off by default. When on, the mode last chosen in an app is stored under the client's bundle ID and applied on activation. If that changes the mode, the status item changes and a short notice names the app, so the change is never silent. Turning the feature off keeps the current mode and ignores the map.

### 9.6 Settings window

| Tab | Contents |
| --- | --- |
| Typing | Method, tone style, lone `w`, `z` and `dz`, English restore (three levels), a box to try typing |
| Shortcuts | Toggle and flip, with a conflict check against system shortcuts; status item |
| Apps | Per-app memory, overrides, pass-through list |
| Words | Learned words: view, delete, clear all |
| Status | Source registered, enabled and selected; install folder; Secure Input; other Vietnamese input methods running; report |
| Help | Secure Input: what it is and what to do |

The interface is in Vietnamese. The Apps tab explains why some apps show an underline.

---

## 10. Build, install, update, uninstall

### 10.1 Commands in the app binary

These run instead of the IMK server, on the main thread, as the logged-in user, never as root:

| Flag | Action |
| --- | --- |
| `--register` | `TISRegisterInputSource` on its own bundle |
| `--enable` | `TISEnableInputSource`, then confirm by listing |
| `--status` | Registered, enabled, selected, ASCII-capable, path, version. Exit code 0 if enabled, 2 if not registered, 3 if registered only |

Without a flag, the program exits unless its bundle is an `.app` directly in one of the two Input Methods folders.

Success is judged only by finding the source in `TISCreateInputSourceList(nil, false)`. The enabled flag and the return code are reported to be wrong at times **[R]**.

### 10.2 Scripts

| Script | Does |
| --- | --- |
| `scripts/swiftw` | Exists. SwiftPM wrapper |
| `scripts/check-sources.sh` | The source checks in section 11 |
| `scripts/test.sh` | The source checks, then `swiftw test` |
| `scripts/build-app.sh` | Source checks, release build, assemble `dist/VieTy.bundle-staging`, fill in versions, sign, verify. The name avoids `.app`, see `field-results.md` |
| `scripts/install.sh` | Install or update in `~/Library/Input Methods`, register, enable, report |
| `scripts/uninstall.sh` | Guided removal |
| `scripts/package.sh` | Not written yet. Build `dist/VieTy.pkg` for `/Library/Input Methods` |

Signing, inner bundle first:

```sh
codesign -f -s - -o runtime "$APP/Contents/Helpers/VieTySettings.app"
codesign -f -s - -o runtime "$APP"
codesign --verify --deep --strict "$APP"
```

This sequence passed on a scratch bundle, and the signed binary ran **[V]**. Do not add entitlements.

### 10.3 Where to install

| | `~/Library/Input Methods` | `/Library/Input Methods`, root-owned |
| --- | --- | --- |
| Admin password | No | Yes |
| Can be selected while an app holds Secure Input | No **[R]** | Yes **[R]** |
| Use | Development and gates | Daily use, recommended |

Choose the daily location before relying on VieTy: moving it later can leave running apps unable to use it until logout **[R]**. Scripts refuse to install if a copy exists in the other folder. The admin step is the user's decision, and no script calls `sudo`.

Package details:

- Mark the bundle as not relocatable in the component plist. Otherwise Installer may update the copy in `dist/` instead.
- `pkgbuild --ownership recommended` gives root ownership.
- The post-install script runs as root, so it must run `--register` and `--enable` as the console user through `launchctl asuser`.

### 10.4 First install

1. `install.sh` stages the bundle beside the destination, then renames it into place.
2. It runs `--register`, then `--enable`. macOS may ask "Allow ... to enable ...?" and warn that the developer can access what is typed. That warning is standard for third-party input methods.
3. It runs `--status`. If the source is missing, it says: **log out, log in, then open System Settings > Keyboard > Input Sources > +, and add VieTy under Vietnamese.**
4. The user selects VieTy in the menu bar and keeps the Apple source as a backup.

Apple support stated in June 2026 that a logout is needed for a new source **[V]**. One project avoids it by deleting undocumented cache files **[R]**. VieTy does not do that.

### 10.5 Update

1. Build, test and verify the signature before touching the installed copy.
2. Move the old bundle to `~/Library/Application Support/VieTy/Previous/VieTy.bundle-previous`, never inside an Input Methods folder, and rename the new one into place.
3. Stop every VieTy process of the same user, wherever it was started, after checking its bundle ID.
4. macOS should start the new process on the next use **[I]**. `open -g -j <bundle>` is the fallback **[R]**.
5. On failure, restore the previous bundle.

With unchanged identifiers, no logout should be needed **[R]**. There is no automatic update check, since the app makes no network connections.

### 10.6 Uninstall

Order matters, because an app cannot remove its own source and a hidden entry can remain **[R]**:

1. The script checks `--status`. If the source is still enabled, it asks the user to remove it with the minus button in System Settings, and stops. It continues by itself only after the codes 2 and 3 (not registered, not enabled). After any other result, for example from a damaged copy, it says that the state is unknown and continues only if the user confirms that VieTy is no longer in the list.
2. It stops the process and moves the bundle to the Trash.
3. It asks whether to delete settings (`defaults delete org.viety.shared`).
4. A root-owned copy is removed by the user in Finder with an admin password.
5. It recommends a logout if an empty entry remains.

### 10.7 Consequences of ad-hoc signing

- **Every build has a new identity.** The designated requirement is the code hash **[V]**. Any privacy permission would be lost on each rebuild, which is another reason to need none.
- **Loading is unproven.** Two projects report ad-hoc builds typing on 27.3; another says macOS 26 refuses unnotarized ones **[R]**. G0 decides.
- **It is not suitable for sharing.** Gatekeeper assessment rejects ad-hoc bundles **[V]**. Other people need a Developer ID certificate and notarization, which require a paid Apple account.
- **Local builds only.** A file built here carries no quarantine flag. A copy sent by chat or browser would.
- **No sandbox in version 1.** So "no network" is a rule enforced by checks, not by macOS. Add the sandbox when a Developer ID exists, with an exception for the connection name.

---

## 11. Privacy

- **No network.** No update check, analytics, crash upload or remote word list.
- **No typed text leaves memory**, with one exception: `learnedWords`. These are the raw keys of words the user explicitly flipped, each with the chosen language. They are shown in Settings, can be deleted, and are never learned in password fields.
- The current word, the previous word and the recent language mix are cleared on focus change, sleep and quit. Reopening keeps one word at most.
- Text read from apps is limited to the length of the current word, or the word just finished, plus two characters, and is discarded after comparison.
- No clipboard, screen or Accessibility access. No files are watched for hidden switches.

`scripts/check-sources.sh`, which `test.sh` and `build-app.sh` run first, fails if it finds:

- `URLSession`, `NWConnection`, `CFSocket`, `import Network`, or socket calls in `Sources/`;
- `CGEventTapCreate`, `CGEvent.tapCreate`, `CGEventPost`, `.post(tap:`, `AXUIElement`, or global event monitors;
- `NSLog`, `os_log` or `Logger` outside `DiagnosticLog.swift`, and `print` outside the command line actions;
- file writing, `TISSelectInputSource`, or a system interface imported by `VietEngine` or `TypingCore`.

`build-app.sh` also fails if the signed bundle has any entitlement.

These are source checks. They show intent and catch accidents; they are not proof against deliberate misuse.

---

## 12. Diagnostics without content

All logging goes through one type. Its cases have no free text:

```swift
enum DiagnosticEvent {
    case activated(trust: Trust)
    case modeChosen(WordMode, reason: ModeReason)
    case replacement(ReplacementOutcome, microseconds: Int)   // matched, stale, dropped, noCaret
    case trustChanged(from: Trust, to: Trust, ProofResult)
    case slowClient(call: ClientCall, milliseconds: Int)
    case languageChanged(LanguageChangeReason)
}
```

- This type is in `TypingCore`, which cannot import `VieTyShared`. The app is passed next to each event. Secure Input is reported by the executable, which watches it.
- `BundleID` can only be created inside `TypingCore`, from the client's `bundleID`. It accepts only the characters an ID can have.
- **Never recorded:** characters, key codes, word text, word length, ranges, window titles, URLs, or the time of a key, a word or an accent. Lengths and timing can reveal content.
- **Always on:** counters per app in memory, such as replacements matched and words dropped. They are lost on quit.
- **Detailed mode:** switched on only in Settings (Status tab), ends after 10 minutes, and writes to the unified log under `org.viety`: first the counters so far, then every 30 seconds and at the end how often each event happened in each app. A duration is the longest of its kind in that time. The entries of one app are sorted by name, so they do not show the order of typing. One line per event would give the time of every word and accent, because the system log stamps each line. Events are skipped in `raw` mode.
- "Copy report" shows the full text before copying it. The user decides whether to send it.

---

## 13. Automated tests

Tests use swift-testing through `scripts/swiftw test`, which works on this Mac **[V]**. There is no XCTest in the Command Line Tools.

### 13.1 Fake text client

`FakeTextClient` holds a document, a selection, marked text, a queue of pending edits and a virtual clock. Faults can be combined:

| Fault | Simulates |
| --- | --- |
| `honest` | TextEdit |
| `ignoresRanges` | Old Qt, LibreOffice |
| `noDocumentAccess`, `zeroCaretNoText` | Warp |
| `chromiumCache` | Ranged edits stay invisible until the page answers; caret inserts show at once |
| `chromiumAnswersOneByOne` | The same, but each change is answered separately, so reports also go back in time |
| `returnSendsMessage` | Chat fields that empty at Return |
| `staleUntilPlainKey` | The reported Claude desktop behaviour |
| `appliesLate(n)` | WhatsApp: edits land after later keys |
| `inlineSuggestion(words)` | Address bar, Excel autofill, Spotlight |
| `firstKeyMustBeReal` | Google Sheets in Safari |
| `cellEntersEditMode` | Excel cell losing the first letter |
| `takesTextAway` | Google Docs |
| `hiddenTerminalField` | VS Code terminal |
| `renumbersPositions` | Cursor |
| `swallowsKeyAfterCommit` | Ghostty and Warp Return; frameworks losing Space |
| `backspaceNotForwarded` | Terminal |
| `autocorrects` | The app changes our word |
| `deactivatesAfterEdit(ms)` | WebKit |
| `nilAnswers`, `wrongLengthAnswers`, `slow(ms)` | Dead or odd clients |

Scripted changes of the text or the caret are part of the random runs, and Secure Input is part of the fake environment.

Fakes encode our understanding of apps. A passing fake is not evidence that the real app works. When a manual test finds a difference, the fake is corrected first, then the code.

### 13.2 Properties, checked with random typing

1. **Safety.** Text outside the current word and a selected suggestion never changes, in any fault combination.
2. **Correctness.** With an honest client, the document equals the engine's output, in direct and marked modes.
3. **Agreement.** When VieTy believes a word is open, `shown` matches an accepted view, or the word is dropped at the next change. After every Backspace, `shown` and `currentText` have equal length.
4. **No lost keys.** Every letter typed appears, transformed or literal, except for faults that swallow keys.
5. **Raw means raw.** In `raw` mode there are no client calls that write, and the engine is never fed.
6. **No double commit and no lost word** for any order of `commitComposition`, `deactivateServer` and keys, including the `commitComposition` that IMK sends on a click outside the marked text.
7. **A drop is final.** After a drop, no replacement or insertion is issued until the next boundary key, click, navigation or focus change.

Random runs print their seed so a failure can be replayed.

Property 1 holds without exception only for apps that answer in time. Runs of the real code with 60,000 sessions of 60 keys each, with the disturbances of 5.4 and 5.5 and switches of the language mixed in:

| Fake app | Sessions damaged |
| --- | --- |
| Every single fault not listed below | 0 |
| `chromiumCache` and `chromiumAnswersOneByOne`, answering after 0.05 to 0.3 s | 0 |
| `chromiumCache`, answering after 0.9 s | 0 |
| `chromiumAnswersOneByOne`, answering after 0.9 s | 3 |
| Two to four faults at once | 14 |

All of these are short words that match outdated text by chance. For late and renumbering fakes the tests therefore allow about one damaged session in 2,000, and none for the others.

### 13.3 Other automated tests

- **Scripted cases** for each bug in section 2.2, named after the symptom, and these:
  - Backspace: `text` x3 then `o` gives `to`; `server` x4 then `t` gives `set`; `tieesngw` x6 then `m` gives `tim`.
  - `chromiumCache`: Backspace followed at once by a tone key; Backspace to an empty word followed at once by `as`; a length-changing replacement followed at once by the next word.
  - Caret 0 in an unknown field: `an`, `as`, `dd`, `dda`, each followed by Space and `as`. The first word is marked to its end with one insertion, the second is direct.
  - Endings: `user` then Cmd+A and Cmd+C; `data` then Down arrow; `data` then Cmd+S; `user` then Cmd+Z (no write); Right arrow with a selected suggestion (no write). Each in direct and marked mode.
  - Drops: a failed check at the second `e` of `nguyeenx` leaves `nguyeenx`; the same at the second `o` of `khoongs`.
  - First letter `w` and `W` with `standaloneW`.
  - Held `a`, `o`, `e`, `d`, `w`, and held `i` after `đi`.
  - Digits: `sha256sex` and `utf8mas` in Telex; keypad digits after `ba` in VNI.
- **Guards against an outdated caret** (4.5): one scripted case each, which fails if only that guard is removed.
- **System reads:** the real click counter and Secure Input state are compared with the system's answers. The holder, its path, the apps, sleep and session notifications are replaced by stand-ins, so the warning, its timer and the clean-up run without a status item.
- **Uninstall:** the decision of `uninstall.sh` against stand-in programs with every exit code. The script itself is never run.
- **Controller shim:** create `VieTyInputController` with a nil server and call `handle` with made-up `NSEvent`s and a fake Objective-C client. This approach was shown to work on this Mac **[V]**.
- **Settings:** defaults, migration, damaged values.
- **Bundle checks:** plist values against code, signature, class lookup, `--status` on an unregistered copy.
- **Budget:** engine plus delivery under 1 ms at the 99th percentile per key with an instant fake client. The click counter and IMK calls are measured separately on the real system.
- **Soak:** one million keys through many sessions; memory must level off.

---

## 14. Manual tests

### 14.1 Cases

Run each case in VieTy and in Apple's own Vietnamese Telex. If both fail the same way, the app is probably at fault.

| ID | Case |
| --- | --- |
| A | `Tieengs Vieetj raats ddepj` slowly, then as fast as possible |
| B | `dd`, `aa`, `as`, `oo` as the first keys in an empty field, then a second word |
| C | Fix a tone mid-word after Backspace; then Space, Backspace, tone key |
| D | Type half a word, click elsewhere, press `s` |
| E | Type over a selected word; type in the middle of existing text |
| F | Mixed text: `test file office windows cuar tooi` |
| G | Return and Tab straight after a word with a tone |
| H | Cmd+A, Cmd+C, Cmd+V, Cmd+Z mid-word |
| I | Switch app mid-word and come back |
| J | Toggle the language mid-word; flip a word |
| K | Option characters and dead keys, such as Option+E then E |
| L | Hold `a`, then `o`; type `user` then Down arrow; `isn't`, `didn't` |
| M | In a slow page: Backspace, arrow key or click, and a word with a tone at once after it |

### 14.2 Apps

| App | Cases | Also check |
| --- | --- | --- |
| TextEdit, Notes, Mail, Messages, Pages | A-L | Autocorrect, text replacement |
| Safari: page, address bar | A-J | Google Sheets selected cell; password field |
| Chrome: page | A-M | Google Docs, Sheets, Word on the web including after autosave |
| Chrome: address bar | A-C, F, G | With a matching history entry showing |
| Word | A-L | Table, comment, header, search box, undo |
| Excel | A-L | New cell, F2 edit, formula bar, sheet name, column with matching entries |
| PowerPoint, Outlook, OneNote, Teams | A-E, G | Search boxes |
| VS Code | A-M | Editor, terminal, search box, command palette, suggestion popup |
| Zalo, Claude, ChatGPT | A-J, L, M | Return to send straight after a word |
| Terminal | A-C, F, G | Claude Code, Vim insert and normal modes, `sudo` password |
| Spotlight | A-C, G | Esc, arrows, a visible suggestion |
| Postman, DBeaver, Flameshot | A-E, H | Cmd+C in Flameshot |
| Finder rename, Save dialog | A-C, G | |
| iPhone Mirroring, AnyDesk | A | Pass-through is right for AnyDesk |
| Lock screen, system password dialog | Password only | Use a wrong test password: each key must add one dot |
| Notification Center, widget fields | A | Reported not to work for third-party methods |

### 14.3 System checks

- Sleep and wake, lock and unlock, fast user switching.
- Another app holding Secure Input, with VieTy already selected and when selecting it again.
- macOS "Add period with double-space" turned on. It is off on this Mac **[V]**, so normal use would miss this bug.
- ABC, U.S. International and one non-US layout.
- Update in place while apps are open.
- No new privacy prompt or indicator on 27.3.1.

Record app version, macOS version, date, mode shown and result.

### 14.4 What cannot be tested automatically here

| Cannot be automated | Why |
| --- | --- |
| Loading, registering and enabling the input method | Changes the user's input sources; needs the Allow dialog and possibly a logout |
| Behaviour in real apps | Needs a registered source and real focus |
| Real-app typing with generated keys | Needs event-posting permission and takes over the keyboard. Generated keys can also behave differently from a keyboard |
| Underline, flicker and how typing feels | Needs a person looking at it |
| Password fields, lock screen, login window | Protected by macOS, and must not be scripted |
| Gatekeeper on another Mac, notarization | No Developer ID here |
| Other macOS versions, Intel | Only 27.3.1 on Apple silicon is available |
| Long-term faults after days of use | Only real use shows them |

A semi-automatic run that types into TextEdit and reads the result may be added later. It would stay optional and run only when the user starts it.

---

## 15. Gates before full implementation

G0 to G5 use a minimal build. Each needs the user's agreement, because it installs an input source.

| Gate | Question | If it fails |
| --- | --- | --- |
| **G0** | Does an ad-hoc build load and type in TextEdit on 27.3.1? Is logout needed? Any privacy prompt? Is it ASCII-capable? | Stop. Get a Developer ID, or revisit the whole approach |
| **G1** | Do Ctrl+Shift shortcuts reach `handle` in TextEdit, Chrome, VS Code and Terminal? Does Ctrl+Shift+Space stay free of conflicts? Do Cmd+A, Cmd+C and Cmd+S reach `handle` before the app acts on them? | Choose another shortcut; the status item still toggles. If Cmd keys never arrive, list the unrestored word as a limit in 2.3 |
| **G2** | Chrome address bar: does one replacement cover the suggestion? | Use marked text in the address bar |
| **G3** | Excel: direct or marked, in cell, F2 and formula bar? | Keep marked text and document the limits |
| **G4** | VS Code editor and terminal: does "prove every word" separate them? Also Word, Zalo, Claude | Set those apps to marked |
| **G5** | If a test app is frozen with `SIGSTOP`, does typing in other apps stall? | Limit reads further; document it |

An optional event tap for Excel is not planned. It would bring back the permission prompts and races this design removes, so it needs its own decision with evidence from G3.

---

## 16. Open decisions for the user

1. **Identifier prefix.** `org.viety` is a placeholder and becomes permanent at first install.
2. **Install folder for daily use.** `/Library` is recommended and needs an admin password.
3. **Sharing with other people.** This needs a paid Apple Developer account.
4. **Defaults.** Proposed: Telex, lone `w` unchanged, traditional tones (`hòa`), per-app memory off.

---

## 17. Sources

**Checked on this Mac (2027-01-01)**

- SDK headers `IMKInputController.h`, `IMKInputSession.h`, `TextInputSources.h`, `CarbonEventsCore.h`.
- Apple's `VietnameseIM.app` plists and entitlements; a read-only list of input sources.
- A scratch package with the layout in 3.2: release build, two passing tests, bundle assembly, ad-hoc signing with hardened runtime, class lookup.
- The click counter, the `IOConsoleUsers` property, bundle IDs of installed apps, system shortcut settings.

**Primary source read**

- Chromium main branch, [`render_widget_host_view_cocoa.mm`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/content/app_shim_remote_cocoa/render_widget_host_view_cocoa.mm): `keyEvent`, `insertText:replacementRange:`, `inputContext`. Installed Chrome and Electron versions may differ from main.
- Apple developer forums: [logout for new sources](https://developer.apple.com/forums/thread/775526).
- Apple: [System & App Protection Override](https://support.apple.com/en-us/149699) and the [27.3 release notes](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes.md).

**Project reports (behaviour only; no code copied)**

- Funput: [direct composition](https://github.com/Funput/Funput/blob/HEAD/docs/features/macos-direct-composition.md), [#720](https://github.com/Funput/Funput/issues/720), [#826](https://github.com/Funput/Funput/issues/826).
- Dau: [compatibility](https://github.com/codefastlabs/dau/blob/HEAD/docs/internal/Compatibility.md), [installation](https://github.com/codefastlabs/dau/blob/HEAD/docs/internal/research/InputMethodInstall.md).
- VietTelex: [typing strategies](https://github.com/ptrinh/VietTelex/blob/HEAD/docs/TYPING-STRATEGIES.md), [IME notes](https://github.com/ptrinh/VietTelex/blob/HEAD/docs/MACOS_IME_NOTES.md), [#181](https://github.com/ptrinh/VietTelex/issues/181).
- XKey: [#264](https://github.com/xmannv/xkey/issues/264), [#309](https://github.com/xmannv/xkey/issues/309), [#343](https://github.com/xmannv/xkey/issues/343). PHTV: [#242](https://github.com/PhamHungTien/PHTV/issues/242), [#246](https://github.com/PhamHungTien/PHTV/issues/246).
- OpenKey (GPL; issues only): [#37](https://github.com/tuyenvm/OpenKey/issues/37), [#344](https://github.com/tuyenvm/OpenKey/issues/344).
- Squirrel (GPL; issues only): [#1162](https://github.com/rime/squirrel/issues/1162), [#1196](https://github.com/rime/squirrel/issues/1196), [#1212](https://github.com/rime/squirrel/issues/1212). Input Source Pro: [#92](https://github.com/runjuu/InputSourcePro/issues/92).
- Apps that swallow Space or Return after a commit: [rune #2763](https://github.com/anomalyco/rune/issues/2763), [herdr-app #93](https://github.com/herdrdev/herdr-app/issues/93).
