# VietEngine specification

Status: draft 2, 2027-01-01, revised after review. Audience: whoever implements `Sources/VietEngine` and its tests.

VietEngine turns keystrokes into Vietnamese text for Telex and VNI, and keeps English and code intact. It is a pure Swift library: standard library only, no AppKit, no Foundation, no I/O, no clock, no logging, no global mutable state. The same calls in the same order always give the same results.

How far this has been checked:

- A throwaway Swift 6 reference engine was written from these rules. The first 445 vectors in section 13 were replayed through it and all agree. The expected values of the first 357 were written by hand before the replay; 10 of the first 344 differed then. Two showed gaps in the rules, which were fixed, and eight were wrong expectations. Draft 2 changed three expected values (229, 317, 318) on purpose and added vectors 358 to 445. After a second review, vector 243 was changed on purpose and vectors 446 to 535 were added; these were replayed only through the real engine, which passes all 535.
- 85,704 key sequences (7,142 syllables, two methods, six key orders) were replayed. Every one gives the intended syllable, except one family that Telex cannot type directly (6.6) and a test-generator slip on `gìn`. Backspace removed exactly the last base letter at every step of every successful sequence.
- **With an empty lexicon**, all 15,798 legal syllables of section 12, typed with marks next to their letters and followed by a space, come out right in VNI, and in Telex except for the same family. With `CoreLexicon` and no context, 125 of them come out as English raw keys in Telex (`as`, `air`, `box`, `docs`, `if`) and 6 in VNI (`co2`, `i3`, `i5`, `o2`, `top1`, `top5`). That is the purpose of the lexicon; 14.4 pins the list down.
- 1,000,000 random sessions with Backspace, held keys, keypad digits, separators and the flip key never let the engine text and the simulated screen differ. In about 836,000 Backspaces inside a word, the text always became exactly one character shorter.
- Nothing was typed into a real app. Statements about other input methods come from the project research, not from tests made here.

## 1. Design in one page

1. **The raw keys of the current word are the only source of truth.** The display is `compose(keys, options)`, a pure function. An implementation may fold incrementally, but must always equal a full recomputation.
2. **Tone belongs to the syllable, not to a letter.** Its position is computed on every render, so it moves by itself when letters are added or deleted.
3. **A mark or tone is accepted only if the result can still become a legal syllable.** Otherwise the key is a plain letter.
4. **When the word can no longer be Vietnamese it shows its raw keys at once**, not at the space.
5. **Words legal in both languages are decided at the word boundary** using a small verdict table and the neighbouring word. Vietnamese wins when it is close.
6. **Every decision can be reversed** with Backspace or the flip key.
7. **The engine always knows what is on screen** (`currentText`). Every output is an edit against that text.

**One exception to rule 1, for Backspace.** When the screen shows raw keys, Backspace only removes the last one; the word stays as shown until the next key. So Backspace always removes exactly one character, and a host can let the app do it. The next key composes again from the remaining keys, which still repairs typos: `tieesngw`, Backspace shows `tieesng`, and a space then gives `tiếng`. `text`, Backspace shows `tex`, and `t` gives `text`. The cost: the repair appears one key late.

## 2. Terms

| Term | Meaning |
|---|---|
| key | one character given to `handle` that became part of the current word |
| letter | one displayed character, with base `a`-`z`, a mark, a case, and the indexes of the keys that made it (`src`) |
| mark | circumflex (â ê ô), horn (ơ ư), breve (ă), stroke (đ) |
| tone | none, sắc, huyền, hỏi, ngã, nặng |
| coda | the consonant letters after the last vowel letter |
| stop coda | `p t c ch k` |
| literal text | the keys of the word, in order, without the keys listed in `cancelled` |
| boundary | a character that is not part of the word; it ends the word |
| vowel | a letter whose base is one of `a e i o u y` |

## 3. Public API

The two Swift blocks below compile together under `-swift-version 6` (checked with the local Swift 6.1). The engine block is a skeleton: keep the signatures, replace the bodies.

### 3.1 Types

```swift
public enum TypingMethod: String, Sendable, Hashable, Codable, CaseIterable { case telex, vni }
public enum ToneStyle: String, Sendable, Hashable, Codable, CaseIterable { case traditional, modern }
public enum RestorePolicy: String, Sendable, Hashable, Codable, CaseIterable { case off, illegalOnly, full }

public struct EngineOptions: Sendable, Hashable, Codable {
    public var method: TypingMethod
    public var toneStyle: ToneStyle
    public var standaloneW: Bool
    public var restore: RestorePolicy
    public var informalOnsets: Bool
    public init(method: TypingMethod = .telex, toneStyle: ToneStyle = .traditional,
                standaloneW: Bool = false, restore: RestorePolicy = .full, informalOnsets: Bool = false) {
        self.method = method; self.toneStyle = toneStyle; self.standaloneW = standaloneW
        self.restore = restore; self.informalOnsets = informalOnsets
    }
}

public enum Language: String, Sendable, Hashable, Codable { case vietnamese, english }

public struct LanguageContext: Sendable, Hashable {
    public var last: Language?
    public var inEnglishPhrase: Bool
    public init(last: Language? = nil, inEnglishPhrase: Bool = false) {
        self.last = last; self.inEnglishPhrase = inEnglishPhrase
    }
    public static let unknown = LanguageContext()
}

public enum Verdict: String, Sendable, Hashable, Codable { case english, preferEnglish, preferVietnamese, vietnamese }

public protocol Lexicon: Sendable {
    func verdict(forKeys keys: String) -> Verdict?
    func isEnglish(_ word: String) -> Bool
    func isEnglishFunctionWord(_ word: String) -> Bool
    func isPlainVietnamese(_ word: String) -> Bool
}

public struct TextEdit: Sendable, Hashable {
    public var deleteCount: Int
    public var insert: String
    public init(deleteCount: Int = 0, insert: String = "") { self.deleteCount = deleteCount; self.insert = insert }
    public static let none = TextEdit()
    public var isEmpty: Bool { deleteCount == 0 && insert.isEmpty }
}

public enum KeyAction: Sendable, Hashable { case consume, passThrough }

/// press: a real key press. autoRepeat: the system repeats a held key. keypad: the numeric keypad.
public enum KeyOrigin: Sendable, Hashable { case press, autoRepeat, keypad }

public struct CommittedWord: Sendable, Hashable {
    public var keys: String
    public var text: String
    public var composed: String
    public var restored: Bool
}

public struct EngineOutput: Sendable, Hashable {
    public var edit: TextEdit
    public var key: KeyAction
    public var committed: CommittedWord?
    public init(edit: TextEdit = .none, key: KeyAction, committed: CommittedWord? = nil) {
        self.edit = edit; self.key = key; self.committed = committed
    }
}

public struct Composition: Sendable, Hashable {
    public var text: String
    public var isLegalSyllable: Bool
    public var isLiteral: Bool
    public var hasUndo: Bool
}
```

Meaning of the options:

| Option | Default | Effect |
|---|---|---|
| `method` | `.telex` | Telex or VNI |
| `toneStyle` | `.traditional` | `hòa, khỏe, thúy`, or `.modern` `hoà, khoẻ, thuý` |
| `standaloneW` | `false` | Telex only. `w` with nothing to modify becomes `ư`. Off matches Simple Telex as the research describes it |
| `restore` | `.full` | `.illegalOnly`: no English decisions. `.off`: the boundary never changes the word. Showing raw keys while typing (rule 4 above) is not affected |
| `informalOnsets` | `false` | accepts `z` and `dz` as onsets (`zậy`, `dzô`) |

`Lexicon.verdict(forKeys:)` is asked with keys as typed, then in lower case, each first after the previous word and a space, as in `xe bus` (8.3). For short forms it is asked with the `'` or `/` that follows (8.1). The other three functions get lower-case text.

`[` and `]` are always boundaries. There is no bracket shortcut for ơ and ư in this version.

### 3.2 Engine

```swift
public struct Engine: Sendable {
    /// Assigning new options calls reset().
    public var options: EngineOptions { didSet { reset() } }
    public var lexicon: any Lexicon
    /// User choices, keyed by lower-cased raw keys. Persisted by the host. Consulted before the lexicon.
    public var learned: [String: Verdict] = [:]
    public private(set) var context: LanguageContext = .unknown

    public init(options: EngineOptions = EngineOptions(), lexicon: any Lexicon) {
        self.options = options; self.lexicon = lexicon
    }

    /// True while the current word holds at least one key.
    public var isComposing: Bool { fatalError("see 3.2") }
    /// Exactly what the host must have on screen for the current word. NFC.
    public var currentText: String { fatalError("see 3.2") }
    /// The raw keys of the current word, original case.
    public var currentKeys: String { fatalError("see 3.2") }

    /// One printable character, or "\n", "\r", "\t". Never call it for keys held with Command or Control.
    /// Send every letter, main-row digit and keypad digit here, in both methods. The engine decides what a digit means.
    public mutating func handle(_ character: Character, origin: KeyOrigin = .press) -> EngineOutput { fatalError("see 3.3") }
    /// Inside a word, currentText always becomes exactly one character shorter.
    public mutating func backspace() -> EngineOutput { fatalError("see 9") }
    /// The flip key: raw keys <-> Vietnamese, for the current word or the word just finished.
    public mutating func toggleRaw() -> EngineOutput { fatalError("see 10") }
    /// Ends the word without a separator (arrow keys, Escape, Command shortcuts) and applies section 8.
    public mutating func commit() -> EngineOutput { fatalError("see 8") }
    /// Forgets everything without producing an edit (mouse click, focus change, failed text check).
    public mutating func reset() { }

    /// The pure function: keys + options -> display. nil if any character is a word boundary.
    public static func compose(_ keys: String, options: EngineOptions = EngineOptions()) -> Composition? { fatalError("see 5") }
}
```

`CoreLexicon` (section 11) is the lexicon that ships with the library; the real initializer may use it as the default argument.

### 3.3 Contract with the host

- Apply `edit` first: delete `deleteCount` characters immediately before the caret, then insert `insert`. Then, if `key` is `.passThrough`, let the app receive the original key. If `.consume`, the app must not see it.
- `edit` is the minimal suffix edit: the common prefix of old and new text is kept.
- All text is NFC and every character it can contain is one UTF-16 unit, so `deleteCount` is also a UTF-16 length.
- A consumed letter whose edit is "delete 0, insert exactly this key" may instead be passed through as a real key press; the engine state is the same. This matters for apps that start editing only on a real key.
- **Backspace.** There are two correct ways to apply it. Either apply the returned edit and consume the key, or let the app delete one character. In the second case the host must keep its own copy of what is on screen, drop its last character, and bring the screen to `currentText` at the next change, not by `edit`. Both are safe because `currentText` always gets exactly one character shorter (14.5); only the tone may sit on another letter (`hoàn` to `hòa`). `architecture.md` uses the second way in direct mode, because consuming a Backspace is reported to delete twice in Chromium.
- **First letter.** It may differ from the key: with `standaloneW`, `w` displays `ư`. Pass a key through only under the rule above, never just because the word is empty.
- After a failed text check, call `reset()` and do not feed the rest of that word: its tail would be composed as a word of its own (`architecture.md` 4.4).
- Call `reset()` whenever the text before the caret is not `currentText`, and on focus change, click or selection change. Call `commit()` for keys that leave the word without inserting a character.
- For shortcuts with Command or Control, call `commit()`, apply its edit, and pass the key. Do not call `handle`. Call `reset()` instead for undo, and for Backspace with Command or Option, which delete more than one character.
- `commit()` can return an edit (`ủe` back to `user`, `dât` back to `data`). Apply it before the arrow, Escape or shortcut reaches the app, or half-converted English is copied, saved or searched.
- Pass `.autoRepeat` for repeats of a held key and `.keypad` for keypad digits (6.8, section 4).
- Before applying the edit of a reopened or flipped finished word (sections 9.3 and 10), the host must check that the screen really ends with that text. If not, `reset()`.
- The engine never stores choices itself. The host writes `learned` and may use `committed` from `toggleRaw()` to do so.
- `handle` ends the word at any character that section 4 does not accept as a key, and returns it as `.passThrough` with the correcting edit and `committed`.

### 3.4 Use in architecture.md

`docs/architecture.md` section 4.1 uses this API under these names. The earlier assumed contract there (`WordEngine`, `feed`, `deleteLastVisible`, `finalText`, `lockLiteral`) is gone. Held keys, once `lockLiteral()`, are `handle(_:origin: .autoRepeat)`.

`Engine` is a value type, so copying it is a snapshot. One instance spans several words of one client, because it holds the last word and the language context.

## 4. Which characters belong to a word

Checked in this order for character `c`:

1. **ASCII letter** `A-Z a-z`: always part of the word.
2. **ASCII digit**:
   1. phase `raw` with nothing cancelled: part of the word (so `utf8`, `sha256sex` stay whole);
   2. empty word, or a keypad digit: boundary;
   3. phase `tail`: part of the word only if it equals the repeated character; otherwise boundary;
   4. Telex, or phase `raw`: boundary;
   5. VNI: part of the word if section 7 finds a use for it, otherwise boundary.
3. **Anything else** (space, punctuation, symbols, line ends, non-ASCII letters): boundary.

Decide from the character the event produced, never from the key position. Shift+3 gives `#`, which is a boundary.

A keypad digit never sets a mark or tone. In VNI `ba` + keypad `1` gives `ba1`. It still counts as a digit at the boundary (`adjacent`, number rule).

If the word is pinned raw (section 10), every ASCII letter and digit is part of it.

## 5. Composition

### 5.1 State of the fold

```text
keys       [Character]   every key, original case
letters    [Letter]      base, mark, upper, src (src[0] is the base key, the rest are mark keys)
tone       Tone          toneKeys [Int]: every key that set, replaced or cleared the tone
tail       [Letter]      literal characters after the syllable, all the same character
phase      composing | tail(character) | raw
cancelled  Set<Int>      mark or tone keys used up by an undo
ooFree     Bool          ô was undone in an oo word (6.6)
literal    Set<Int>      keys that only type themselves (6.8)
loose      Bool          marks were typed in an unusual order (8.4)
```

All start empty, `none`, `composing` or `false`.

### 5.2 One letter key

Let `k` be the lower-case key and `up` whether it is upper case. Add the key to `keys`, then:

1. **Phase `raw`:** nothing else to do.
2. **Phase `tail(t)`:** if `k == t` and there is no case break, append `k` to `tail`. Otherwise phase becomes `raw`; on a case break also empty `cancelled`.
3. **Phase `composing`:**
   1. If `ooFree` and `k` is `o`, go to 5.3 (append).
   2. Try the mark rules of section 6. VNI has none for letters.
   3. **Case break:** if `up`, the previous key of the word is a lower-case letter, and the key was either unused or used as an undo, then discard the effect of step 2: phase `raw`, `cancelled` empty. This keeps `asString`, `isActive`, `passWord`. A case change on a key that applies a mark is fine (`VieetJ` gives `Việt`).
   4. If the key was not used, append it (5.3).

### 5.3 Appending a plain letter

1. Let `L` be `letters` plus the new letter, normalised (5.4).
2. If `L` is plausible with the current tone (5.5), it becomes `letters`.
3. Otherwise, if the current syllable is complete (5.6) and its last letter has base `k`, start a **stretch**: `tail = [k]`, phase `tail(k)`. This keeps `điiii`, `rồiii`, `đùuuu`.
4. Otherwise phase becomes `raw`.

Phase `raw` is final for that key sequence. Only a key typed after Backspace leaves it, by recomputing (9.1).

### 5.4 Normalising the pair uo

Find the first place where a letter with base `u` is directly followed by one with base `o`, ignoring a `u` that follows `q`. If the `o` has a circumflex, or neither letter has a horn, do nothing. Otherwise:

- letters follow the pair: both get a horn (`thuơ` + `ng` gives `thương`, and `truwong` gives `trương`);
- the pair ends the word and `o` has a horn: `u` gets a horn, except when what precedes the pair is exactly empty, `h`, `th` or `kh`, where `u` is plain (`huơ`, `thuở`, `khuơ`, but `dươ`);
- the pair ends the word and only `u` has a horn: leave it (`thưo` while typing).

### 5.5 Plausible

`plausible(letters, tone)` is true if there is no vowel. Otherwise both must hold:

- the toneless lower-case string is in `Prefixes` (12.5);
- if the tone is huyền, hỏi or ngã, the coda is not a stop coda.

A word without vowels is always plausible, so abbreviations such as `đt`, `đc`, `NĐ` stay.

### 5.6 Complete

A word is complete if it is not in phase `raw` and either:

- it has no vowel; or
- its toneless string is in `Syllables` (12.4), and if its coda is a stop coda the tone is sắc or nặng (coda `k` may also have no tone: `đăk`).

If the string is not in `Syllables` and ends with the same unmarked vowel repeated, strip the repeats down to one and test again (`đùu`). In phase `tail` this tests `letters` only.

### 5.7 Rendering

- Phase `raw`: the literal text.
- Otherwise: each letter with its mark and its own case, the tone added to the letter chosen by 5.8, then `tail` exactly as typed.

Use a fixed table of the 12 vowels by 6 tones. Do not use Unicode normalisation at run time.

### 5.8 Where the tone goes

The nucleus starts at the first vowel. Skip it if it is the `u` of initial `qu`, or the `i` of initial `gi` when another vowel follows. It runs to the last adjacent vowel. If nothing is left (`q`, `qu`), the word cannot take a tone. Take the first rule that applies:

1. The **last** of ă, â, ê, ô, ơ in the nucleus: `tiếng, chuyển, người, rượu, thuở`.
2. The first ư: `mứa, cứu`.
3. One vowel: that vowel.
4. Three or more vowels: the second: `ngoài, ngoèo, khuỷu`.
5. Two vowels and a consonant after them: the second: `hoàn, huỳnh, quýt`.
6. Two vowels at the end of the word: the first: `mía, mùa, hòa`. With `.modern`, the second if the pair is `oa`, `oe` or `uy`: `hoà, khoẻ, thuý`.

The two styles differ only in rule 6. `quý`, `giá` and `hoàn` are the same in both.

## 6. Mark keys

### 6.1 Keys

| Effect | Telex | VNI |
|---|---|---|
| sắc, huyền, hỏi, ngã, nặng | `s f r x j` | `1 2 3 4 5` |
| remove the tone | `z` | `0` |
| circumflex | `a e o` on the same vowel | `6` on a, e, o |
| horn | `w` on u, o | `7` on u, o |
| breve | `w` on a | `8` on a |
| stroke | `d` | `9` |

Every rule returns "used" or "not used". Not used means append (Telex) or boundary (VNI). Marks may be typed anywhere after their target.

### 6.2 Tone key

1. No nucleus: not used.
2. Same tone as now: undo (6.7).
3. Not plausible with the new tone: not used. So `catf` stays `catf`.
4. Otherwise set the tone and record the key. A later tone replaces an earlier one (`toanfs` gives `toán`) and sets `loose`.

**Remove the tone:** if there is a tone, clear it and record the key. If not: not used.

### 6.3 Setting a mark

"Set mark `m` on letter `i`" means: copy the letters, set the mark (replacing any other), add the key to `src`, normalise (5.4). If the result is not plausible, fail and change nothing. On success set `loose` if `i` was not the last letter or a tone key had already been typed.

### 6.4 Circumflex

Scan `letters` from right to left over the allowed bases (Telex: only the base equal to `k`; VNI `6`: a, e, o):

1. It already has a circumflex: undo (6.7).
2. It is the `o` of a `uo` pair whose `u` has a horn: remove that horn and set the circumflex (`buowco` gives `buôc`). Skip this if the `u` is a standalone ư.
3. Otherwise set the mark. On success stop; on failure continue left.

No letter found: not used.

### 6.5 Horn and breve

Telex `w` uses bases u, o, a. VNI `7` uses u, o.

1. **Pair.** If there is a `uo` pair (as in 5.4):
   - If it is already finished, meaning `o` has a horn and either `u` has one too or the open-pair exception of 5.4 applies: undo (6.7). But if the horn of `o` came only from 5.4, so that no key made it, record this key in the `src` of `o` and change nothing else. `nguwoiwf` gives `người`, and one more `w` undoes.
   - Otherwise give both a horn, add the key to the `src` of `o`, and of `u` only if `u` had no horn yet, normalise, and keep it if plausible. Set `loose` if `o` was not the last letter or a tone key had been typed.
2. **Single letter.** Scan right to left over the bases, skipping the `u` of `qu`. The mark is breve for a, horn for u and o.
   - It already has that mark: undo (6.7).
   - Otherwise set it. On success stop; on failure continue left. This is why `muaw` gives `mưa` and `hoaw` gives `hoă`.
3. **Standalone w** (Telex with `standaloneW`): if `letters` plus a new `ư` is plausible, append that letter with the case of the `w` key.
4. Otherwise not used.

VNI `8`: step 2 with base a only.

### 6.6 Stroke, and the oo words

Stroke:

1. A letter already has a stroke: undo (6.7).
2. The first letter is `d`, and the word has a vowel or is just that letter: set the stroke on it. So `duowcd`, `did` and `dd` work.
3. No vowel and the last letter is `d`: set the stroke on it (`NDd` gives `NĐ`).
4. Otherwise not used.

**xoong, boong, soóc.** In Telex `oo` is ô, so these need a third `o`. When undoing ô on the **last** letter, if `letters` plus a plain `o` is still plausible, append that `o` as a normal letter instead of starting a tail, keep composing, and set `ooFree`. `xooongf` then gives `xoòng`. VNI needs no exception.

### 6.7 Undo by repeating the key

The repeated key removes the mark or tone and types itself once as a literal. The syllable is then closed: the same key keeps repeating, and any other letter turns the whole word into its literal text.

- **Mark:** the letter loses its mark and its mark keys. Add the latest of those keys to `cancelled`. Start `tail(k)`; the new tail character owns the removed mark keys plus this key. For a finished pair, do this for both letters together.
- **Tone, one tone key so far:** the same, with the tone key.
- **Tone, several tone keys so far** (an override or a removal): add the last tone key to `cancelled` and set phase `raw`. So `carss` gives `cars`.
- **Standalone ư** hit directly: remove the letter, cancel its key, and start `tail(w)` with the case of the first `w` (`ww` gives `w`). If a tone key was typed, or ư is not the last letter, or it is part of a finished pair: phase `raw`, nothing cancelled.

| Keys | Display | Why |
|---|---|---|
| `ass`, `asss` | `as`, `ass` | undo, then the tail repeats |
| `offic` | `ofic` | literal text without the cancelled `f` |
| `cofffee` | `coffee` | three `f` type two |
| `tieengss` | `tiêngs` | only the tone is undone |

### 6.8 Held keys

A held key types itself, once per event, and is never a mark, a tone or an undo. For `handle(k, origin: .autoRepeat)`:

1. If the word is empty or pinned raw, or its last key is not `k`, treat it as `.press`.
2. In phase `composing`, if the last key did not become an unmarked letter (it was used as a mark or tone), add that key to `literal` and recompute the word. This takes the mark back.
3. Add the new key to `literal`.

In the fold, a key in `literal` skips the case break and section 6. In phase `composing` it starts `tail(k)`, in `tail(k)` it is appended, otherwise the phase is or becomes `raw`. Nothing is cancelled, so no letter is lost. The flags belong to the keys and are kept when Backspace recomputes.

| Keys | Display |
|---|---|
| `a`, then three repeats | `aaaa` |
| `aa`, then two repeats | `aaaa` |
| `ddi`, then two repeats of `i` | `điii` |
| `yes`, then two repeats of `s` | `yesss` |

## 7. VNI specifics

- A digit is tried against section 6 only in phase `composing`. If it has no use it ends the word and passes through: `a71` stays `a71`, and `a8n76` gives `ăn76`.
- Digits are never mark keys without a target, so `mp3` and `h264` are untouched.
- `a6`, `o6` and so on are plain letters plus digits. `aa`, `ee`, `dd`, `w` have no special meaning.

**Numbers at the boundary** (`restore == .full`, phase `composing`, nothing cancelled). Let `run` be the digits at the end of `keys`, and `elsewhere` whether any earlier key is a digit. If `run` is not empty, treat it as a number when any of these holds:

- it contains `0` after its first digit (`bai10`, `nam2024`);
- it contains at least three digits from 0 to 5 (`bai123`);
- the boundary character is itself a digit, and `elsewhere` is false (`bai19`).

The committed text is then `compose(keys without run)` followed by `run`, so `na8m2024` gives `năm2024`. While typing, the normal VNI result stays visible.

**Names and codes at the boundary** (`restore == .full`). These rules come before the number rule. All of them need a word whose digits all follow its letters, so `tie6ng11` is not affected. Commit `raw` if any of these holds:

- the boundary is `@`, or the word began directly after `_` or `@` (`hoa1@gmail.com`, `user_hoa1`);
- something was cancelled: the digit is part of a number, and the undo would lose it (`thang11/2024`, `phong22`, `U22`);
- the word is one vowel plus digits and began directly after a digit (`12A1`);
- the word is one **capital** vowel plus digits, and `comp` is not one of the one-letter words `Á À Ả Ê Ế Ì Ỉ Ô Ồ Ố Ổ Ơ Ờ Ớ Ở Ợ Ú Ù Ủ Ư Ừ Ứ Ý Ỷ` (`A4`, `E5`), or the base is a, e or u and `loose` is set (`A12`, `U17`, `U21`).

So `O73` still gives `Ở`, `A2` gives `À` and `Y1` gives `Ý`, which start sentences all the time. `A1`, `A2` and `A3` are codes only after a word such as `lớp` or `phòng` (section 11), because `châu Á` is typed `cha6u A1`. Known costs: `Ạ`, `Ó` and `Í` as whole words in capitals need the flip key, and so does `phong1` typed by undoing (`phong11`), which is shown only until the boundary.

Known cost: `toan10`, typed to clear a tone, shows `toan` but commits as `toan10`. Clear the tone with Backspace, or use the flip key. Two-digit numbers without a zero stay ambiguous: `thang12` gives `thàng`, because changing a tone by typing the next digit is a documented UniKey habit.

## 8. At the word boundary

### 8.1 Order of decisions

`raw` is all keys in original case; `comp` is the composed text; `low` is `raw` in lower case. Take the first rule that applies.

| # | Condition | Commit | Pin if reopened |
|---|---|---|---|
| 1 | word pinned raw | `raw` | raw |
| 2 | word pinned composed | `comp` | composed |
| 3 | `comp == raw` | `raw` | auto |
| 3a | `.full`, and the word is part of an address: `://` came before it without a space in between | `raw` | raw |
| 4 | `.full` and `learned[low]` is `.english` / `.vietnamese` | `raw` / `comp` | raw / auto |
| 5 | `restore == .off` | `comp` | auto |
| 5a | `.full`, the boundary is `'` or `’`, and the verdict for `low` + `'` is `.english`; the same with `/` | `raw` | raw |
| 5b | VNI names and codes (section 7) | `raw` | raw |
| 6 | VNI number rule (section 7) | see there | raw |
| 7 | something was cancelled, `.full`, and `isEnglish(low)` | `raw` | raw |
| 8 | something was cancelled, phase `composing`, not complete | literal text | auto |
| 9 | something was cancelled | `comp` | auto |
| 10 | phase `tail` (a stretch) | `raw` if `.full` and `isEnglish(low)`, else `comp` | raw / auto |
| 11 | not complete | `raw` | auto |
| 12 | `restore == .illegalOnly` | `comp` | auto |
| 13 | legal in both languages (8.3) | by verdict | raw / auto |
| 14 | otherwise | `comp` | auto |

`learned` values `.preferEnglish` and `.preferVietnamese` are ignored by rule 4.

Rule 5a is for English contractions. `isn`, `didn`, `doesn` and `hasn` before `'t` are legal Vietnamese syllables. They are English only before an apostrophe, so `hasn`, space still gives `hán`, and `'cos'` still gives `'có'`. With `/` it covers `w/o` and `w/` when `standaloneW` is on.

Rule 7 is what saves `office`, `pass`, `necessary`, `tests`. The undone form stays visible until the boundary. Habitual undoing still works, because `thiss` and `iss` are not words; `ass`, `hiss` and `iff` are deliberately not in the list, so they give `as`, `his`, `if`. So are the rare words `buss` and `poss`, for `bus` and `pos`.

Rule 11 covers a stop coda with a mark but no tone (`data`, `boot`), and unfinished vowels (`saw`, `duow`).

`illegalOnly` still applies rules 8 to 11 without the word list. `off` shows `dât` for `data`.

### 8.2 Language context

`context` starts as `.unknown`. After each committed word, look at its text in lower case:

| The word | New context |
|---|---|
| has a non-ASCII letter, or `isPlainVietnamese` | last = vietnamese, phrase = false |
| `My` with a capital, and last = vietnamese | unchanged, because it is a name (`Trà My`) |
| `isEnglishFunctionWord` | last = english, phrase = true |
| verdict `.english`, or text differs from `comp`, or (not complete, has a vowel, two or more characters) | last = english, phrase unchanged |
| anything else (`to`, `man`, `Kim`) | unchanged |

"Phrase" is `inEnglishPhrase`. Only function words start one. Vietnamese sentences are full of English nouns (`source code tên`, `user có`), so a noun must not pull the next word into English.

After the word is resolved, the boundary characters `.` `!` `?` end the phrase but keep `last`: a Vietnamese sentence is nearly always followed by another one (`nóng quá. Tô phở`). Line ends set `.unknown`, because code often follows a comment and a new line can be anything. `reset()` does too.

### 8.3 Verdicts

If the previous word and exactly one space come before this word, the verdict is first looked up for the previous word as committed, in lower case, plus a space and `raw`, then `low`. So `xe bus` stays while `con bus` gives `con bú`. Otherwise, or if there is no such entry, it is `lexicon.verdict(forKeys: raw)`, so that `CO2` and `OS` can have entries of their own. If that is nil, it is `lexicon.verdict(forKeys: low)`. If that is nil too and `isEnglish(low)`: `.preferEnglish` when `loose`, else `.preferVietnamese`. If neither, rule 14 applies.

| Verdict | Raw keys win when |
|---|---|
| `.english` | always |
| `.preferEnglish` | `adjacent`, or the last word was not Vietnamese |
| `.preferVietnamese` | `adjacent`, or `inEnglishPhrase` |
| `.vietnamese` | never |

`adjacent` is true if the boundary character is a digit or one of `_ @ \ # =`, or if the word began directly after one of these, or after a `.` that itself directly followed a word (`file.rar`, `config.max`). It is also true for every word of a path, up to the next space: something that begins with `/`, `~/`, `./` or `../` after a space or at the start (`/etc/nginx/conf.d`). Such words are usually code. `/ . : -` after the word do not count, because `và/hoặc` and `số:` are ordinary Vietnamese. In `...max` the last dot does not follow a word, so it does not count either. Words that are in no list are never affected by `adjacent`, not even after `word.`: many people type no space after a full stop, and `xong.Roofi` must give `xong.Rồi`.

### 8.4 Loose order

`loose` is set when a mark landed on a letter that was not the last one, when a mark came after a tone key, or when a tone was replaced. `there`, `these`, `theme`, `did` and `cars` are loose. It is weak evidence for English, used only for listed words without a verdict.

## 9. Backspace

### 9.1 Inside a word

Backspace removes the last **displayed** character together with every key that made it. `currentText` always becomes exactly one character shorter.

**The screen shows keys.** This is phase `raw`, a word pinned raw, or a reopened word (9.3) whose text is not its composition. Remove the last key that is not cancelled, and any cancelled keys between it and the previous visible key. Do not compose for display: `currentText` is the remaining keys without the cancelled ones. The word is now **held raw**. Further Backspaces work the same way. The next letter, digit, boundary, `commit()` or flip composes from the remaining keys and ends the hold. An empty word loses its pin.

**The screen shows a composition.** Choose the keys to drop, then recompute:

- **Phase `tail`:** the `src` of the last tail character.
- **Phase `composing`:** the `src` of the last letter, except keys that are also in the `src` of an earlier letter that still has a mark. If no nucleus remains, drop all tone keys too.

Dropping keys from the middle can put a capital directly after a small letter that was not its neighbour when typed (`osOTo`, Backspace leaves `osT`). Such a capital is never a case break (5.2), so the screen still goes from `óTo` to `óT`.

The output is `.consume` with the edit from the old to the new text. It can move a tone (`hoàn` to `hòa`) or change a horn (`thương` to `thuơ` after two), but never the length by more than one. Section 3.3 says how the host may leave the deletion to the app.

| Keys | Screen | Why |
|---|---|---|
| `text`, Backspace x3, `o` | `to` | the screen and the keys are both `t` before the `o` |
| `server`, Backspace x4, `t` | `set` | both are `se` |
| `khoongd`, Backspace, `s` | `khống` | `khoong` is shown, then composed with the `s` |

`chứ` + Backspace leaves the keys `ch`, so nothing old reappears later. `ref` from `reff` + Backspace leaves `re`, and `f` then gives `rè`.

### 9.2 Nothing to delete

With an empty word and nothing to reopen: `.passThrough`, no edit.

### 9.3 Reopening the finished word

If the last call ended a word with exactly one separator that is not a tab or line end, Backspace returns `.passThrough` (the app deletes the separator) and the word becomes current again:

- `currentText` is the committed text, and `context` returns to its value before that word;
- if the committed text is not the composition, the word is held raw (9.1);
- the pin comes from 8.1. Words restored as English stay raw while editing. Words restored because they were unfinished compose again on the next key, so `bieet`, space, Backspace, `s` gives `biết`.

Any other key, a second separator, `commit()` or `reset()` removes the chance to reopen. A word committed as mixed text by the number rule (`năm2024`) cannot be reopened or flipped.

## 10. The flip key

`toggleRaw()` switches between `raw` and `comp`. If both are equal it returns `.passThrough` with no edit, so a host that binds it to Escape does not steal the key.

- **Current word:** if the screen shows `raw`, show `comp` and pin composed; otherwise show `raw` and pin raw. A composed pin stops every boundary rule, so `biêt` or any unusual form can be forced.
- **Finished word**, under the condition of 9.3: the edit covers the word and its separator. The output carries `committed` with the new choice, and `context` is updated to that language.

The flip composes from the keys, so it also ends a raw hold (9.1). A word pinned raw takes every digit (section 4). When such a word is composed again, no key is lost: a main-row digit that would have ended the word turns it into phase `raw` with nothing cancelled, and a keypad digit counts as a held key (6.8), so it only types itself.

Learning: when the user flips a **finished** word, the host may set `learned[keys in lower case]` to `.english` or `.vietnamese`. Store it on the device only. The engine does not learn by itself.

## 11. Lexicon

The lists shown in this section are hand-written for this project. One more list is generated from a third-party word list and carries its notice; see "Generated list" below. Keys are lower-case raw keys, except the contractions and acronyms shown below. The research frequency lists were used only to check the choices, not copied.

**How the verdicts were chosen.** `.english`: the Vietnamese form is rare as a word on its own. `.vietnamese`: the Vietnamese form is so common that English must never win (`có`, `sẽ`, `cô`, `mô`, `bếp`). Between them, `.preferEnglish` and `.preferVietnamese`.

`.english` means the Vietnamese form can only be reached with the flip key, so it must be earned. The rule: if the research list of Vietnamese subtitles has the Vietnamese form more often than the English one, the verdict is at most `.preferEnglish`, so a preceding Vietnamese word wins (`hình chóp`, `nói dóc`, `bệnh gút`, `trời rét`, VNI `con cò`). `barn`, `hast` and `maxi` are `.preferVietnamese`, because people who type the tone right after the vowel get `bản`, `hát` and `mãi` that way. Forms that no usual key order produces (`burst` for `bút`) do not count.

Exceptions, by judgement and without data on office or technical chat: `test vest cost seen tips row rows term bots pair` stay `.english`, although the lists are close or favour Vietnamese. They are everyday loans in mixed text. `tét` and `vét` can still be typed `tets` and `vets`; `típ` and `sên` need the flip key. `var` stays `.preferEnglish`, because it starts lines of code. `mix`, `tax` and `sax` do too, because `mĩ`, `tã` and `sã` are words; they are English after the words listed below. `gif` and `conf` can only be `.preferVietnamese`, because they type `gì` and `còn`. `Too` with a capital is the surname `Tô` more often than an English sentence. The opposite error also exists: `xem docs` gives `xem dóc` until the user flips it once and the host learns it.

Acronyms are listed in capitals only where the Vietnamese form is not a likely word. There is no general rule for short all-capital words, because headings start with them: `HOJ VAF TEEN` must give `HỌ VÀ TÊN`, and `MAX SOOS` must give `MÃ SỐ`.

`.english`:

```text
the of is if or us his her here how row see sees seem seems seen soon room rooms door doors down towns
days says pays does dose loser nose hose those chose horse sore tore ore lore chore hoes test most cost
past post vest dust burst born horn porn torn thorn norm term terms perm harm charm darn burn turn turns
urn pair poor peer honor major donor liar loans boar roar soar oar beers cheer cheers meets troops hoops
roofs boom loom doom runs guns sins puts dots bots ops pops tips trips maps pips pups rows lows queue
queues ox ex aux er sirs u23 top5 was war won wow away dawn isn' didn' doesn' hasn' CO2 O2 AR ASAP ASR
DDR DDoS EOS GIS IR NAS OS POS SAS SOS USA UX ux pos exe paris mary lisa laura pixar nora rosa luis kira
doris lars marx chosen taxi taxis visa visas sofa sofas virus reset param params manga mama gas axis
refs defs vars gifs chown cons reps mins norms chairs momo dir par roas los i3 i5 top1 w/ VAR CORS ECS
EMS SES ES SO2 NO2 Su24 Su25 Su27 Su34 Su35 Su57
wrong wrongs worst worn worm worms wars sworn wax dwarf
```

`.preferEnglish`:

```text
per this as has list mix tax box sax low too tree trees roof var def ref bus host lost sets pest pee
town gown vow now arm nor chest rays air sir bits lets chops cops docs guts hips lays toes tops traps
lips laps gaps yr co2 o2 must best rest trust toast boost roost lust dorm hero corn lose keeps deer owns
ax sons ere os rar gary dora lois chats secs
```

`.preferVietnamese`:

```text
car cars been own last its max hair chair tar moon noon queen teen teens bee beef cow bow tow chef thus
quest rust cats hats bats mats nets nuts vans bans songs deps lair moor boon loon hens pens dens bays
hays roots loops cuts hits cups caps cans lots boots chips six bar char beer lens tee bust cast mast
nest bees boo barn hast maxi asp lungs Too Secs gif conf es w lama cocos
tapas locos
```

`.vietnamese`:

```text
coo loo moo beeps vows cows ow cos sex mow sow dos hos mas mos
```

After these words the verdict is `.english`, whatever the word has otherwise. Each line gives the keys, then the words before them:

```text
bus: xe vé đón trạm bến tuyến chuyến đi
bar: quán quầy đi vào
list: gửi cái xem bảng lập lên file
mix: cách tự phối bản nhạc để biết dễ hãy
tax: trả thuế khai nộp hoàn tính phí trừ trước sau chưa gồm
sax: kèn thổi chơi tiếng
too: me
A1 A2 A3: lớp khối phòng nhà khu tòa toà tháp block lô dãy tầng cổng cửa ghế bàn hàng ô cột bảng nhóm hạng bằng loại mẫu mã số giấy khổ cỡ size tuyến đường độ án đề câu bài vitamin galaxy audi
```

`isEnglish` (no verdict of their own):

```text
off offer offers offered offering office offices officer officers official officially offline offset
offsets offside offshore coffee coffees toffee traffic effect effects effective effort efforts efficient
efficiency affair affairs affect affects afford affiliate buffer buffers buffet buffalo suffer suffix
suffixes puff cuff diff diffs differ different difference differences difficult difficulty diffuse
traffics muffin raffle baffle giraffe sufficient chauffeur caffeine pass passed passes passing passage
passenger passengers passion passive passport password passwords mass masses massive massage message
messages messaging messenger mess messy miss missed misses missing mission missions missile less lesson
lessons lesser loss losses lasso boss bosses bossy toss tosses kiss kisses kissed moss bass gossip
assert asserts assertion assess assessment asset assets assign assigned assignment assist assistant
assistance associate association assume assumed assumption assure assemble assembly assault possible
possibly possibility possess possession necessary necessarily necessity essay essential essence session
sessions issue issues issued tissue tissues dessert desserts assassin vessel tassel arrow arrows array
arrays arrange arranged arrangement arrest arrested arrive arrived arrives arriving arrival barrel
barrier barriers carry carried carries carrier carriers carrying carrot carrots marry married marriage
merry sorry hurry curry cherry berry terry harry correct corrected correction correctly corridor corrupt
corruption correspond current currently currency narrow narrator narrative error errors terror terrorist
horror horrible terrible terrific terrain territory mirror mirrors borrow borrowed tomorrow sorrow
surround surrounding torrent irregular irrelevant irritate hurricane parrot quarrel daddy tests lists
costs hosts posts rests nests pests trusts lasts chests casts toasts boosts cheese cheeses defense
defend defends defender defer senses horses nurses uses basis oasis disaster theses testes cosmos
reference references refer refers resets referral detest deeper keeper keepers beeper deepest deepen
esteem serene veneer teepee there these theme themes did dad dads deed deeds papa data mongo bongo mono
homo dodo dojo torso photo photos arms turf surf serf hers bars tiara aura lexer queer moron verse terse
dense tense sense nurse diarrhea pajama pajamas refuse reuse defuse www asus barry carrie cassie garrett
harris harrison larry marissa missy morris murray nissan perry pierre ross russell russia russian
russians tiffany affected affection arrangements assuming associated coffin differently essentially gasp
gasps kissing losers loses messed messing offended offense offensive officials pieces referring seemed
suffered suffering surrender surrounded terribly terrified terrorists versus irr curr deepseek wifi errno
cassandra offboard offboarding passcode passcodes swiss
```

`isEnglish` must return false for `ass`, `hiss` and `iff`, including in any larger list.

`isEnglishFunctionWord`:

```text
the is are was were been has have had does did of at by for from with and or not it its he she they we
you i my your his her our their this that these those there what when where who how why which will would
could should if but into about
```

`isPlainVietnamese`, words without marks that show the sentence is Vietnamese. Personal names and words that are also common in English are left out:

```text
anh em cho khi nhau trong theo sau xem xin nghe nhanh ngay quen chung trung khoan tay mua xong chia ta
con sao ra ai tin hay tao bao qua quan hai xe cha nay gia quay vui gian sinh trai kia tra thay mang xa
coi cao sai kinh mau tinh khu danh tranh hy ngon thanh nguy phim giao ngu hoa tham mong trang phi suy
vua nghi quanh ghi ly binh cung khai chim nha phong xanh xinh khoa truy thua thang quy ngoan xung vai
giam kho phu trao canh treo tuy bia ngang doanh
```

**Generated list.** `GeneratedEnglish.swift` adds rarer words to `isEnglish`. It comes from the ESDB (formerly SCOWL) list, size 60, US, without Australian data. It keeps the words of two or more letters `a-z` whose Telex result, with `standaloneW` off or on, differs from the word and is an undo, a stretch or complete: 3,184 of 79,094 words. `GeneratedEnglishTests` writes the file and says how. The ESDB notice is in that file and in `Resources/ESDB-notice.txt`, which ships in the app. Some of these words are also Vietnamese typed with the marks last; `lama`, `cocos`, `tapas` and `locos` have a verdict for that reason (`Lâm`, `cốc`).

**Measured** on the research word lists. These lists also guided the verdicts, so read the numbers as relative, not as a promise. "First lists" are the hand-written lists before the second review, without the generated list. English is given twice, because the filter matters:

- **All tokens:** every `a`-`z` word of the English list, with names and fragments (46,717 words).
- **ESDB words only:** the 31,265 of them that are in the ESDB list. This leaves out names and contraction fragments, so it looks better than real use.

`isn`, `didn`, `doesn` and `hasn` were measured before an apostrophe, where they always occur; everything else before a space.

| English tokens wrong, Telex, `.full` | all tokens | ESDB words only |
|---|---|---|
| no word list | 10.99% | 11.65% |
| first lists, no context | 0.85% | 0.83% |
| first lists, after `the` | 0.32% | 0.24% |
| `CoreLexicon`, no context | 0.73% | 0.69% |
| `CoreLexicon`, after `the` | 0.14% | 0.05% |
| `CoreLexicon` and `standaloneW`, no context | 0.73% | 0.69% |
| `CoreLexicon` and `standaloneW`, after `the` | 0.15% | 0.05% |

Most of what is left without context is `been last own car its six hair`, whose Vietnamese readings (`bên lát ơn cả`) are common words. After `the` it is mostly words with the verdict `.vietnamese` (`sex`, `cos`) and names (`gus`, `maya`, `rex`).

Vietnamese was measured in three key orders: tone key at the end of the word (`banr`), tone key right after the vowel (`barn`), and all marks at the end (`theme` for `thêm`).

| Vietnamese tokens broken, `CoreLexicon` | no context | after `anh` | after `anh.` |
|---|---|---|---|
| Telex, tone at the end | 0.061% | 0.006% | 0.006% |
| Telex, tone after the vowel | 0.070% | 0.008% | 0.008% |
| Telex, marks at the end | 0.199% | 0.006% | 0.006% |
| VNI, any order | 0.003% | 0.000% | not measured |
| VNI, first letter capital | 0.006% | 0.004% | not measured |

With the first lists the last column was the same as the first one (0.060% in the first row), because a full stop cleared the context. The VNI rise with a capital is `Ạ`, `Ó`, `Í` and the like, which are now codes (section 7).

## 12. Syllable tables

Strings are toneless, lower case, with marks.

### 12.1 Onsets

```text
(none) b c ch d đ g gh gi h k kh l m n ng ngh nh p ph qu r s t th tr v x
```

### 12.2 Rimes

Plain rimes:

```text
a ac ach ai am an ang anh ao ap at au ay
ăc ăm ăn ăng ăp ăt
âc âm ân âng âp ât âu ây
e ec em en eng eo ep et
ê êch êm ên ênh êp êt êu
i ia ich im in inh ip it iu iêc iêm iên iêng iêp iêt iêu
o oc oi om on ong op ot ooc oong
ô ôc ôi ôm ôn ông ôp ôt
ơ ơi ơm ơn ơp ơt
u ua uc ui um un ung up ut uôc uôi uôm uôn uông uôt
ư ưa ưc ưi ưm ưn ưng ưt ưu ươc ươi ươm ươn ương ươp ươt ươu
y
```

Glide rimes:

```text
oa oac oach oai oam oan oang oanh oao oap oat oay
oăc oăm oăn oăng oăt oe oen oeo oet
uân uâng uât uây uê uêch uên uênh uêt uêu
uy uya uych uyn uynh uyp uyt uyu uyên uyêt
```

Rimes written with initial y, used only without an onset:

```text
yêm yên yêng yêt yêu
```

Rimes after `qu` (complete list for that onset):

```text
a ac ach ai an ang anh ao ap at au ay ăc ăm ăn ăng ăp ăt âc ân âng ât ây âu
e en eo et ê ên êch ênh êt êu ơ ơi ơn ơt y ych ynh yt yn yên yêt i it in ôc
```

### 12.3 Which onset takes which rime

| Onset | Allowed rimes |
|---|---|
| `gh ngh k` | plain rimes that begin with e, ê, i or y |
| `c g ng` | plain rimes that do not |
| `gi` | plain rimes that do not begin with i or y |
| (none) | plain rimes except those beginning with iê; also the initial-y rimes |
| `qu` | only its own list |
| all others | all plain rimes |

The rime `y` alone is allowed only after: (none) h k l m s t th v.

Glide rimes are allowed only after: (none) ch d đ h kh l n ng nh s t th tr x.

With `informalOnsets`, `z` and `dz` take all plain rimes except `y`.

Whole syllables added as exceptions (the only open uơ forms besides quơ; gì, gìn, giếng; loan words; names):

```text
uơ huơ khuơ thuơ gi gin giêng giêc kan kông goa boa voa roa voan gioăng buyt phuy ruy krông buk đăk lăk păk
```

### 12.4 Syllables

`Syllables` is the union of everything in 12.3. An implementation must assert these counts: **3,439** strings (3,669 with `informalOnsets`), and **15,798** when combined with the tones allowed by 5.6. A test list of 7,184 syllables from the research has 42 that this grammar rejects, nearly all misspellings or foreign words (`guy`, `kon`, `quóc`).

Legal does not mean "a real word".

### 12.5 Prefixes

For every string in `Syllables`, take every prefix of length 1 or more, and every variant in which any subset of its marked letters is replaced by the plain letter (ă â to a, ê to e, ô ơ to o, ư to u, đ to d). `Prefixes` is the set of all of these: **4,928** strings (5,256 with `informalOnsets`).

Build both sets once from the tables, in an immutable `static let`. Packing up to 8 letters at 5 bits each into a `UInt64` avoids string hashing.

## 13. Test vectors

How to replay a vector: start a new engine with `CoreLexicon` and an empty screen, feed each symbol, and apply every output as in 3.3. "Expected" is the whole screen.

| Symbol | Call |
|---|---|
| `␣` | `handle(" ")` |
| `⏎` | `handle("\n")` |
| `⌫` | `backspace()`; on `.passThrough` delete one screen character |
| `⇄` | `toggleRaw()` |
| `↻` | the previous key again, `handle(character, origin: .autoRepeat)` |
| `№` | the next digit comes from the keypad, `handle(digit, origin: .keypad)` |
| `⎋` | `commit()` |
| other | `handle(character)` |

Where no boundary is given, the expected text is what is visible in mid-word. Options not listed have their default.

### A. Everyday words, Telex

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 1 | `tieengs` | Telex | - | `tiếng` |
| 2 | `vieetj` | Telex | - | `việt` |
| 3 | `nuowcs` | Telex | - | `nước` |
| 4 | `dduwowngf` | Telex | - | `đường` |
| 5 | `nguwowif` | Telex | - | `người` |
| 6 | `ngoon` | Telex | - | `ngôn` |
| 7 | `nguwx` | Telex | - | `ngữ` |
| 8 | `ddawng` | Telex | - | `đăng` |
| 9 | `ddeen` | Telex | - | `đên` |
| 10 | `khoong` | Telex | - | `không` |
| 11 | `thaays` | Telex | - | `thấy` |
| 12 | `muaf` | Telex | - | `mùa` |
| 13 | `muwa` | Telex | - | `mưa` |
| 14 | `chuyeenr` | Telex | - | `chuyển` |
| 15 | `nguyeenx` | Telex | - | `nguyễn` |
| 16 | `khuyur` | Telex | - | `khuỷu` |
| 17 | `ngoeof` | Telex | - | `ngoèo` |
| 18 | `khoais` | Telex | - | `khoái` |
| 19 | `ruwowuj` | Telex | - | `rượu` |
| 20 | `yeeu` | Telex | - | `yêu` |
| 21 | `nghieeng` | Telex | - | `nghiêng` |
| 22 | `hoawcj` | Telex | - | `hoặc` |
| 23 | `xuaan` | Telex | - | `xuân` |
| 24 | `luaatj` | Telex | - | `luật` |
| 25 | `quaan` | Telex | - | `quân` |
| 26 | `thuees` | Telex | - | `thuế` |
| 27 | `ddi` | Telex | - | `đi` |
| 28 | `af` | Telex | - | `à` |
| 29 | `ys` | Telex | - | `ý` |
| 30 | `uoongs` | Telex | - | `uống` |

### B. Key order freedom

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 31 | `tieesng` | Telex | - | `tiếng` |
| 32 | `tiesnge` | Telex | - | `tiếng` |
| 33 | `tiengse` | Telex | - | `tiếng` |
| 34 | `tiengees` | Telex | - | `tienges` |
| 35 | `dduowcj` | Telex | - | `được` |
| 36 | `duocwjd` | Telex | - | `được` |
| 37 | `duowngfd` | Telex | - | `đường` |
| 38 | `nuocws` | Telex | - | `nước` |
| 39 | `nuoiw` | Telex | - | `nươi` |
| 40 | `muaw` | Telex | - | `mưa` |
| 41 | `luuw` | Telex | - | `lưu` |
| 42 | `chuaw` | Telex | - | `chưa` |
| 43 | `hoacwj` | Telex | - | `hoặc` |
| 44 | `huouw` | Telex | - | `hươu` |
| 45 | `truwong` | Telex | - | `trương` |
| 46 | `ngoafi` | Telex | - | `ngoài` |

### C. qu and gi

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 47 | `gif` | Telex | - | `gì` |
| 48 | `ginf` | Telex | - | `gìn` |
| 49 | `gias` | Telex | - | `giá` |
| 50 | `giaf` | Telex | - | `già` |
| 51 | `gieets` | Telex | - | `giết` |
| 52 | `gieengs` | Telex | - | `giếng` |
| 53 | `giuwowngf` | Telex | - | `giường` |
| 54 | `giuwax` | Telex | - | `giữa` |
| 55 | `quas` | Telex | - | `quá` |
| 56 | `quys` | Telex | - | `quý` |
| 57 | `quowr` | Telex | - | `quở` |
| 58 | `quoocs` | Telex | - | `quốc` |
| 59 | `quyeenr` | Telex | - | `quyển` |
| 60 | `quets` | Telex | - | `quét` |
| 61 | `quoas` | Telex | - | `quoas` |

### D. Tone placement

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 62 | `hoaf` | Telex | - | `hòa` |
| 63 | `hoaf` | Telex | toneStyle .modern | `hoà` |
| 64 | `hoafn` | Telex | - | `hoàn` |
| 65 | `hoafn` | Telex | toneStyle .modern | `hoàn` |
| 66 | `khoer` | Telex | - | `khỏe` |
| 67 | `khoer` | Telex | toneStyle .modern | `khoẻ` |
| 68 | `thuys` | Telex | - | `thúy` |
| 69 | `thuys` | Telex | toneStyle .modern | `thuý` |
| 70 | `quys` | Telex | toneStyle .modern | `quý` |
| 71 | `mias` | Telex | - | `mía` |
| 72 | `mias` | Telex | toneStyle .modern | `mía` |
| 73 | `huynhf` | Telex | - | `huỳnh` |
| 74 | `thuowr` | Telex | - | `thuở` |
| 75 | `tueej` | Telex | - | `tuệ` |
| 76 | `ngoaif` | Telex | - | `ngoài` |
| 77 | `muar` | Telex | toneStyle .modern | `mủa` |
| 78 | `hoaj` | Telex | - | `họa` |
| 79 | `xoef` | Telex | toneStyle .modern | `xoè` |
| 80 | `quyts` | Telex | - | `quýt` |

### E. uo plus w

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 81 | `huow` | Telex | - | `huơ` |
| 82 | `thuow` | Telex | - | `thuơ` |
| 83 | `thuowng` | Telex | - | `thương` |
| 84 | `duow` | Telex | - | `dươ` |
| 85 | `quow` | Telex | - | `quơ` |
| 86 | `khuow` | Telex | - | `khuơ` |
| 87 | `thuown` | Telex | - | `thươn` |
| 88 | `buowco` | Telex | - | `buôc` |
| 89 | `buoocw` | Telex | - | `bươc` |

### F. Cancel by repeating

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 90 | `ass` | Telex | - | `as` |
| 91 | `asss` | Telex | - | `ass` |
| 92 | `aaa` | Telex | - | `aa` |
| 93 | `aaaa` | Telex | - | `aaa` |
| 94 | `ddd` | Telex | - | `dd` |
| 95 | `dadd` | Telex | - | `dad` |
| 96 | `eee` | Telex | - | `ee` |
| 97 | `ooo` | Telex | - | `oo` |
| 98 | `aww` | Telex | - | `aw` |
| 99 | `uww` | Telex | - | `uw` |
| 100 | `uoww` | Telex | - | `uow` |
| 101 | `tieengss` | Telex | - | `tiêngs` |
| 102 | `toansz` | Telex | - | `toan` |
| 103 | `toanfs` | Telex | - | `toán` |
| 104 | `toanfss` | Telex | - | `toanfs` |
| 105 | `carss` | Telex | - | `cars` |
| 106 | `losz` | Telex | - | `lo` |
| 107 | `loz` | Telex | - | `loz` |
| 108 | `cofffee` | Telex | - | `coffee` |
| 109 | `reff` | Telex | - | `ref` |
| 110 | `awa` | Telex | - | `â` |
| 111 | `aaw` | Telex | - | `ă` |

### G. oo words

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 112 | `xooong` | Telex | - | `xoong` |
| 113 | `xooongf` | Telex | - | `xoòng` |
| 114 | `booong` | Telex | - | `boong` |
| 115 | `sooocs` | Telex | - | `soóc` |
| 116 | `xoong` | Telex | - | `xông` |
| 117 | `tooons` | Telex | - | `toón` |
| 118 | `tooons␣` | Telex | - | `toons␣` |
| 119 | `xooongo` | Telex | - | `xoongo` |

### H. Stretching

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 120 | `ddiii` | Telex | - | `điii` |
| 121 | `ddii` | Telex | - | `đii` |
| 122 | `roofiii` | Telex | - | `rồiii` |
| 123 | `chaofooo` | Telex | - | `chàoooo` |
| 124 | `ddufuuu` | Telex | - | `đùuuu` |
| 125 | `ddufu␣` | Telex | - | `đùu␣` |
| 126 | `quasaaa` | Telex | - | `quáaa` |
| 127 | `ddiiin` | Telex | - | `ddiiin` |

### I. Upper and lower case

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 128 | `VIEETJ` | Telex | - | `VIỆT` |
| 129 | `Vieetj` | Telex | - | `Việt` |
| 130 | `DDUWOWNGF` | Telex | - | `ĐƯỜNG` |
| 131 | `Dduwowngf` | Telex | - | `Đường` |
| 132 | `dDi` | Telex | - | `đi` |
| 133 | `DDDi` | Telex | - | `DDi` |
| 134 | `DDD` | Telex | - | `DD` |
| 135 | `VieetJ` | Telex | - | `Việt` |
| 136 | `NDd` | Telex | - | `NĐ` |
| 137 | `SDD` | Telex | - | `SĐ` |
| 138 | `ddt` | Telex | - | `đt` |
| 139 | `ddc␣` | Telex | - | `đc␣` |
| 140 | `UWOWNG` | Telex | - | `ƯƠNG` |
| 141 | `asString` | Telex | - | `asString` |
| 142 | `isActive` | Telex | - | `isActive` |
| 143 | `passWord` | Telex | - | `passWord` |
| 144 | `iPhone` | Telex | - | `iPhone` |

### J. Standalone w

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 145 | `tw` | Telex | - | `tw` |
| 146 | `tw` | Telex | standaloneW | `tư` |
| 147 | `w` | Telex | standaloneW | `ư` |
| 148 | `W` | Telex | standaloneW | `Ư` |
| 149 | `ww` | Telex | standaloneW | `w` |
| 150 | `uww` | Telex | standaloneW | `uw` |
| 151 | `nhw` | Telex | standaloneW | `như` |
| 152 | `twf` | Telex | standaloneW | `từ` |
| 153 | `www␣` | Telex | standaloneW | `www␣` |
| 154 | `was␣` | Telex | standaloneW | `was␣` |
| 155 | `window` | Telex | - | `window` |
| 156 | `wow␣` | Telex | standaloneW | `wow␣` |
| 157 | `truwowngf` | Telex | standaloneW | `trường` |

### K. Illegal at once, so literal

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 158 | `text` | Telex | - | `text` |
| 159 | `windows` | Telex | - | `windows` |
| 160 | `user` | Telex | - | `ủe` |
| 161 | `user␣` | Telex | - | `user␣` |
| 162 | `class` | Telex | - | `class` |
| 163 | `string` | Telex | - | `string` |
| 164 | `function` | Telex | - | `function` |
| 165 | `their` | Telex | - | `their` |
| 166 | `catf` | Telex | - | `catf` |
| 167 | `start` | Telex | - | `start` |
| 168 | `from` | Telex | - | `from` |
| 169 | `good` | Telex | - | `good` |
| 170 | `make` | Telex | - | `make` |
| 171 | `camera` | Telex | - | `camera` |

### L. Incomplete at the boundary

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 172 | `data` | Telex | - | `dât` |
| 173 | `data␣` | Telex | - | `data␣` |
| 174 | `boot␣` | Telex | - | `boot␣` |
| 175 | `keep␣` | Telex | - | `keep␣` |
| 176 | `law␣` | Telex | - | `law␣` |
| 177 | `saw␣` | Telex | - | `saw␣` |
| 178 | `bieet␣` | Telex | - | `bieet␣` |
| 179 | `papa.` | Telex | - | `papa.` |
| 180 | `nurse␣` | Telex | - | `nurse␣` |
| 181 | `duow␣` | Telex | - | `duow␣` |
| 182 | `bieets␣` | Telex | - | `biết␣` |

### M. Undo versus English double letters

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 183 | `office␣` | Telex | - | `office␣` |
| 184 | `offic` | Telex | - | `ofic` |
| 185 | `coffee␣` | Telex | - | `coffee␣` |
| 186 | `off␣` | Telex | - | `off␣` |
| 187 | `pass␣` | Telex | - | `pass␣` |
| 188 | `less,` | Telex | - | `less,` |
| 189 | `message␣` | Telex | - | `message␣` |
| 190 | `necessary␣` | Telex | - | `necessary␣` |
| 191 | `tests␣` | Telex | - | `tests␣` |
| 192 | `issue␣` | Telex | - | `issue␣` |
| 193 | `error:` | Telex | - | `error:` |
| 194 | `password=` | Telex | - | `password=` |
| 195 | `array[` | Telex | - | `array[` |
| 196 | `pass123` | Telex | - | `pass123` |
| 197 | `ass␣` | Telex | - | `as␣` |
| 198 | `thiss␣` | Telex | - | `this␣` |
| 199 | `iff␣` | Telex | - | `if␣` |
| 200 | `cheese␣` | Telex | - | `cheese␣` |
| 201 | `Different␣` | Telex | - | `Different␣` |
| 202 | `OFF␣` | Telex | - | `OFF␣` |

### N. Words legal in both languages

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 203 | `this` | Telex | - | `thí` |
| 204 | `this␣` | Telex | - | `this␣` |
| 205 | `This␣` | Telex | - | `This␣` |
| 206 | `THIS␣` | Telex | - | `THIS␣` |
| 207 | `if␣` | Telex | - | `if␣` |
| 208 | `is␣` | Telex | - | `is␣` |
| 209 | `of␣` | Telex | - | `of␣` |
| 210 | `test␣` | Telex | - | `test␣` |
| 211 | `there␣` | Telex | - | `there␣` |
| 212 | `these␣` | Telex | - | `these␣` |
| 213 | `cos␣` | Telex | - | `có␣` |
| 214 | `sex␣` | Telex | - | `sẽ␣` |
| 215 | `car␣` | Telex | - | `cả␣` |
| 216 | `max␣` | Telex | - | `mã␣` |
| 217 | `teen␣` | Telex | - | `tên␣` |
| 218 | `list␣` | Telex | - | `list␣` |
| 219 | `detest␣` | Telex | - | `detest␣` |
| 220 | `tiara␣` | Telex | - | `tiara␣` |

### O. Context

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 221 | `lafm␣this␣` | Telex | - | `làm␣thí␣` |
| 222 | `function␣cos␣` | Telex | - | `function␣có␣` |
| 223 | `it␣has␣been␣` | Telex | - | `it␣has␣been␣` |
| 224 | `user␣car␣` | Telex | - | `user␣cả␣` |
| 225 | `source␣code␣teen␣` | Telex | - | `source␣code␣tên␣` |
| 226 | `this␣car␣` | Telex | - | `this␣car␣` |
| 227 | `the␣queen␣` | Telex | - | `the␣queen␣` |
| 228 | `this.␣car␣` | Telex | - | `this.␣cả␣` |
| 229 | `hai␣list␣` | Telex | - | `hai␣lít␣` |
| 230 | `mootj␣list␣` | Telex | - | `một␣lít␣` |
| 231 | `car_` | Telex | - | `car_` |
| 232 | `max1` | Telex | - | `max1` |
| 233 | `@last␣` | Telex | - | `@last␣` |
| 234 | `test.c` | Telex | - | `test.c` |
| 235 | `list@` | Telex | - | `list@` |
| 236 | `car/` | Telex | - | `cả/` |
| 237 | `vaf/hoawcj␣` | Telex | - | `và/hoặc␣` |
| 238 | `coo␣` | Telex | - | `cô␣` |
| 239 | `theme␣` | Telex | - | `theme␣` |
| 240 | `lafm␣theme␣` | Telex | - | `làm␣thêm␣` |
| 241 | `tooi␣did␣` | Telex | - | `tôi␣đi␣` |
| 242 | `arms␣` | Telex | - | `arms␣` |
| 243 | `anh␣gas␣` | Telex | - | `anh␣gas␣` |

### P. Restore policy options

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 244 | `this␣` | Telex | restore .illegalOnly | `thí␣` |
| 245 | `data␣` | Telex | restore .illegalOnly | `data␣` |
| 246 | `office␣` | Telex | restore .illegalOnly | `ofice␣` |
| 247 | `data␣` | Telex | restore .off | `dât␣` |
| 248 | `text␣` | Telex | restore .off | `text␣` |

### Q. Place names and informal onsets

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 249 | `DDawks␣Lawks` | Telex | - | `Đắk␣Lắk` |
| 250 | `ddawk␣` | Telex | - | `đăk␣` |
| 251 | `Kroong␣` | Telex | - | `Krông␣` |
| 252 | `Hoongf␣Koong␣` | Telex | - | `Hồng␣Kông␣` |
| 253 | `Kanj␣` | Telex | - | `Kạn␣` |
| 254 | `xe␣buyts␣` | Telex | - | `xe␣buýt␣` |
| 255 | `zaayj␣` | Telex | - | `zaayj␣` |
| 256 | `zaayj␣` | Telex | informalOnsets | `zậy␣` |
| 257 | `dzooj` | Telex | informalOnsets | `dzộ` |

### R. VNI

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 258 | `tie6ng1` | VNI | - | `tiếng` |
| 259 | `tieng61` | VNI | - | `tiếng` |
| 260 | `vie65t` | VNI | - | `việt` |
| 261 | `d9u7o7ng2` | VNI | - | `đường` |
| 262 | `duong972` | VNI | - | `đường` |
| 263 | `vuon72` | VNI | - | `vườn` |
| 264 | `nuoc71` | VNI | - | `nước` |
| 265 | `huo7` | VNI | - | `huơ` |
| 266 | `thuo73` | VNI | - | `thuở` |
| 267 | `a8n` | VNI | - | `ăn` |
| 268 | `d9i` | VNI | - | `đi` |
| 269 | `quy1` | VNI | - | `quý` |
| 270 | `gi2` | VNI | - | `gì` |
| 271 | `xoong2` | VNI | - | `xoòng` |
| 272 | `hoa2` | VNI | toneStyle .modern | `hoà` |
| 273 | `D9O62` | VNI | - | `ĐỒ` |
| 274 | `a11` | VNI | - | `a1` |
| 275 | `a66` | VNI | - | `a6` |
| 276 | `o77` | VNI | - | `o7` |
| 277 | `a88` | VNI | - | `a8` |
| 278 | `d99` | VNI | - | `d9` |
| 279 | `toan21` | VNI | - | `toán` |
| 280 | `toan20` | VNI | - | `toan` |
| 281 | `toan21␣` | VNI | - | `toán␣` |
| 282 | `tie6ng11` | VNI | - | `tiêng1` |
| 283 | `a71` | VNI | - | `a71` |
| 284 | `a8n76` | VNI | - | `ăn76` |
| 285 | `o87` | VNI | - | `o87` |
| 286 | `see␣this␣` | VNI | - | `see␣this␣` |
| 287 | `office␣` | VNI | - | `office␣` |

### S. VNI numbers

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 288 | `mp3` | VNI | - | `mp3` |
| 289 | `h264` | VNI | - | `h264` |
| 290 | `utf8` | VNI | - | `utf8` |
| 291 | `covid19` | VNI | - | `covid19` |
| 292 | `bai10␣` | VNI | - | `bai10␣` |
| 293 | `bai10` | VNI | - | `bai` |
| 294 | `bai19␣` | VNI | - | `bai19␣` |
| 295 | `nam2024␣` | VNI | - | `nam2024␣` |
| 296 | `na8m2024␣` | VNI | - | `năm2024␣` |
| 297 | `ta6ng27␣` | VNI | - | `tầng7␣` |
| 298 | `u23␣` | VNI | - | `u23␣` |
| 299 | `co2␣` | VNI | - | `co2␣` |
| 300 | `a1b` | VNI | - | `a1b` |
| 301 | `abc123` | VNI | - | `abc123` |
| 302 | `i18n` | VNI | - | `i18n` |
| 303 | `phong101␣` | VNI | - | `phong101␣` |
| 304 | `to6o` | VNI | - | `tôo` |

### T. Backspace inside a word

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 305 | `tieengs⌫` | Telex | - | `tiến` |
| 306 | `hoafn⌫` | Telex | - | `hòa` |
| 307 | `loanj⌫` | Telex | - | `lọa` |
| 308 | `thuowng⌫⌫` | Telex | - | `thuơ` |
| 309 | `thuowng⌫⌫⌫` | Telex | - | `thu` |
| 310 | `duow⌫` | Telex | - | `dư` |
| 311 | `chuws⌫` | Telex | - | `ch` |
| 312 | `chuws⌫ajk` | Telex | - | `chajk` |
| 313 | `thaaa⌫⌫aa` | Telex | - | `thâ` |
| 314 | `reff⌫f` | Telex | - | `rè` |
| 315 | `asss⌫` | Telex | - | `as` |
| 316 | `tieesngw` | Telex | - | `tieesngw` |
| 317 | `tieesngw⌫` | Telex | - | `tieesng` |
| 318 | `text⌫` | Telex | - | `tex` |
| 319 | `text⌫t␣` | Telex | - | `text␣` |
| 320 | `office⌫⌫⌫` | Telex | - | `of` |
| 321 | `dduowcj⌫⌫⌫⌫` | Telex | - | (empty) |
| 322 | `cas⌫⌫⌫` | Telex | - | (empty) |
| 323 | `xooong⌫⌫⌫` | Telex | - | `xo` |
| 324 | `duong972⌫` | VNI | - | `đườn` |
| 325 | `a11⌫` | VNI | - | `a` |
| 326 | `ddiii⌫` | Telex | - | `đii` |
| 327 | `DDD⌫` | Telex | - | `D` |

### U. Backspace after a separator

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 328 | `thays␣⌫` | Telex | - | `tháy` |
| 329 | `thays␣⌫a` | Telex | - | `thấy` |
| 330 | `bieet␣⌫s␣` | Telex | - | `biết␣` |
| 331 | `this␣⌫` | Telex | - | `this` |
| 332 | `this␣⌫s` | Telex | - | `thiss` |
| 333 | `office␣⌫` | Telex | - | `office` |
| 334 | `office␣⌫⌫` | Telex | - | `offic` |
| 335 | `thays␣␣⌫a` | Telex | - | `tháy␣a` |
| 336 | `thays⏎⌫a` | Telex | - | `tháya` |
| 337 | `viet␣⌫ej␣` | Telex | - | `việt␣` |

### V. Flip key

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 338 | `this⇄` | Telex | - | `this` |
| 339 | `this⇄⇄` | Telex | - | `thí` |
| 340 | `this⇄␣` | Telex | - | `this␣` |
| 341 | `this␣⇄` | Telex | - | `thí␣` |
| 342 | `this␣⇄⇄` | Telex | - | `this␣` |
| 343 | `cos⇄␣` | Telex | - | `cos␣` |
| 344 | `data⇄␣` | Telex | - | `data␣` |
| 345 | `bieet␣⇄` | Telex | - | `biêt␣` |
| 346 | `bieet⇄⇄␣` | Telex | - | `biêt␣` |
| 347 | `cos␣⇄` | Telex | - | `cos␣` |
| 348 | `text⇄` | Telex | - | `text` |
| 349 | `this␣␣⇄` | Telex | - | `this␣␣` |
| 350 | `cos⇄t␣` | Telex | - | `cost␣` |

### W. Mixed sentences

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 351 | `tooi␣ddang␣fix␣bug␣trong␣file␣config.` | Telex | - | `tôi␣đang␣fix␣bug␣trong␣file␣config.` |
| 352 | `API␣sex␣trar␣veef␣error␣code␣` | Telex | - | `API␣sẽ␣trả␣về␣error␣code␣` |
| 353 | `deploy␣leen␣server␣test␣nhes!` | Telex | - | `deploy␣lên␣server␣test␣nhé!` |
| 354 | `"ddungs",␣(sai)` | Telex | - | `"đúng",␣(sai)` |
| 355 | `50dd` | Telex | - | `50đ` |
| 356 | `don't␣` | Telex | - | `don't␣` |
| 357 | `https://test.com/reset?` | Telex | - | `https://test.com/reset?` |

### X. Backspace on raw words

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 358 | `text⌫⌫⌫o` | Telex | - | `to` |
| 359 | `server⌫⌫⌫⌫t` | Telex | - | `set` |
| 360 | `tieesngw⌫⌫⌫⌫⌫⌫m` | Telex | - | `tim` |
| 361 | `tieesngw⌫␣` | Telex | - | `tiếng␣` |
| 362 | `khoongd⌫` | Telex | - | `khoong` |
| 363 | `khoongd⌫s` | Telex | - | `khống` |
| 364 | `ddiiin⌫⌫⌫⌫` | Telex | - | `dd` |
| 365 | `data␣⌫⌫` | Telex | - | `dat` |
| 366 | `office␣⌫⌫⌫␣` | Telex | - | `offi␣` |
| 367 | `twfw` | Telex | standaloneW | `twfw` |

### Y. Apostrophes

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 368 | `isn't␣` | Telex | - | `isn't␣` |
| 369 | `didn't␣` | Telex | - | `didn't␣` |
| 370 | `doesn't␣` | Telex | - | `doesn't␣` |
| 371 | `hasn't␣` | Telex | - | `hasn't␣` |
| 372 | `isn’t␣` | Telex | - | `isn’t␣` |
| 373 | `didn’t␣` | Telex | - | `didn’t␣` |
| 374 | `doesn’t␣` | Telex | - | `doesn’t␣` |
| 375 | `hasn’t␣` | Telex | - | `hasn’t␣` |
| 376 | `anh␣isn't␣` | Telex | - | `anh␣isn't␣` |
| 377 | `i␣didn't␣` | Telex | - | `i␣didn't␣` |
| 378 | `he␣doesn't␣` | Telex | - | `he␣doesn't␣` |
| 379 | `tooi␣hasn't␣` | Telex | - | `tôi␣hasn't␣` |
| 380 | `Isn't␣` | Telex | - | `Isn't␣` |
| 381 | `hasn␣` | Telex | - | `hán␣` |
| 382 | `'cos'␣` | Telex | - | `'có'␣` |
| 383 | `isn't␣` | Telex | restore .illegalOnly | `ín't␣` |

### Z. Verdicts and the preceding word

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 384 | `hinhf␣chops␣` | Telex | - | `hình␣chóp␣` |
| 385 | `chops␣` | Telex | - | `chops␣` |
| 386 | `quay␣cops␣` | Telex | - | `quay␣cóp␣` |
| 387 | `nois␣docs␣` | Telex | - | `nói␣dóc␣` |
| 388 | `the␣docs␣` | Telex | - | `the␣docs␣` |
| 389 | `beenhj␣guts␣` | Telex | - | `bệnh␣gút␣` |
| 390 | `mawts␣hips␣` | Telex | - | `mắt␣híp␣` |
| 391 | `tuwf␣lays␣` | Telex | - | `từ␣láy␣` |
| 392 | `toes␣luwar␣` | Telex | - | `toes␣lửa␣` |
| 393 | `yr␣laij␣` | Telex | - | `yr␣lại␣` |
| 394 | `bans␣barn␣` | Telex | - | `bán␣bản␣` |
| 395 | `barn␣` | Telex | - | `bản␣` |
| 396 | `the␣barn␣` | Telex | - | `the␣barn␣` |
| 397 | `trowif␣rest␣` | Telex | - | `trời␣rét␣` |
| 398 | `cais␣must␣` | Telex | - | `cái␣mút␣` |
| 399 | `banhs␣test␣` | Telex | - | `bánh␣test␣` |
| 400 | `banhs␣tets␣` | Telex | - | `bánh␣tét␣` |
| 401 | `hast␣` | Telex | - | `hát␣` |
| 402 | `con␣co2␣` | VNI | - | `con␣cò␣` |
| 403 | `khi1␣CO2␣` | VNI | - | `khí␣CO2␣` |
| 404 | `Kim␣list␣` | Telex | - | `Kim␣list␣` |

### AA. Acronyms, files, code and names

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 405 | `Mac␣OS␣` | Telex | - | `Mac␣OS␣` |
| 406 | `UI/UX␣` | Telex | - | `UI/UX␣` |
| 407 | `POS␣` | Telex | - | `POS␣` |
| 408 | `mays␣POS␣` | Telex | - | `máy␣POS␣` |
| 409 | `setup.exe␣` | Telex | - | `setup.exe␣` |
| 410 | `file.rar␣` | Telex | - | `file.rar␣` |
| 411 | `index.asp␣` | Telex | - | `index.asp␣` |
| 412 | `asp␣dungj␣` | Telex | - | `áp␣dụng␣` |
| 413 | `import␣os⏎` | Telex | - | `import␣os⏎` |
| 414 | `os.path␣` | Telex | - | `os.path␣` |
| 415 | `self.pos␣` | Telex | - | `self.pos␣` |
| 416 | `config.max␣` | Telex | - | `config.max␣` |
| 417 | `xong.␣Max␣` | Telex | - | `xong.␣Mã␣` |
| 418 | `...max␣` | Telex | - | `...mã␣` |
| 419 | `Paris␣` | Telex | - | `Paris␣` |
| 420 | `HOJ␣VAF␣TEEN␣` | Telex | - | `HỌ␣VÀ␣TÊN␣` |
| 421 | `MAX␣SOOS␣` | Telex | - | `MÃ␣SỐ␣` |

### AB. Held keys

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 422 | `a↻↻↻` | Telex | - | `aaaa` |
| 423 | `o↻↻↻` | Telex | - | `oooo` |
| 424 | `e↻↻` | Telex | - | `eee` |
| 425 | `d↻↻↻` | Telex | - | `dddd` |
| 426 | `w↻↻` | Telex | - | `www` |
| 427 | `w↻↻` | Telex | standaloneW | `www` |
| 428 | `ddi↻↻` | Telex | - | `điii` |
| 429 | `ddi↻↻␣` | Telex | - | `điii␣` |
| 430 | `aa↻↻` | Telex | - | `aaaa` |
| 431 | `yes↻↻` | Telex | - | `yesss` |
| 432 | `yes↻↻⌫⌫⌫` | Telex | - | `ye` |
| 433 | `a1↻↻` | VNI | - | `a111` |
| 434 | `a↻↻n` | Telex | - | `aaan` |

### AC. Digits and the keypad

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 435 | `sha256sex␣` | Telex | - | `sha256sex␣` |
| 436 | `utf8mas␣` | Telex | - | `utf8mas␣` |
| 437 | `sha№2№5№6sum` | Telex | - | `sha256sum` |
| 438 | `ba№1` | VNI | - | `ba1` |
| 439 | `toan№1␣` | VNI | - | `toan1␣` |
| 440 | `toan1␣` | VNI | - | `toán␣` |
| 441 | `ba1№2` | VNI | - | `ba12` |

### AD. Ending without a character

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 442 | `user⎋` | Telex | - | `user` |
| 443 | `data⎋` | Telex | - | `data` |
| 444 | `vieetj⎋` | Telex | - | `việt` |
| 445 | `this⎋` | Telex | - | `this` |

### AE. Loanwords, short forms and plurals

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 446 | `ddi␣xe␣bus␣` | Telex | - | `đi␣xe␣bus␣` |
| 447 | `con␣bus␣` | Telex | - | `con␣bú␣` |
| 448 | `xe,␣bus␣` | Telex | - | `xe,␣bú␣` |
| 449 | `ddi␣taxi␣` | Telex | - | `đi␣taxi␣` |
| 450 | `mua␣sofa␣` | Telex | - | `mua␣sofa␣` |
| 451 | `quans␣bar␣` | Telex | - | `quán␣bar␣` |
| 452 | `bar␣` | Telex | - | `bả␣` |
| 453 | `cachs␣mix␣ddoof␣` | Telex | - | `cách␣mix␣đồ␣` |
| 454 | `thaamr␣mix␣` | Telex | - | `thẩm␣mĩ␣` |
| 455 | `trar␣tax␣` | Telex | - | `trả␣tax␣` |
| 456 | `thay␣tax␣` | Telex | - | `thay␣tã␣` |
| 457 | `mootj␣list␣xawng␣` | Telex | - | `một␣lít␣xăng␣` |
| 458 | `guiwr␣list␣` | Telex | - | `gửi␣list␣` |
| 459 | `xem␣VAR␣` | Telex | - | `xem␣VAR␣` |
| 460 | `the␣pros␣and␣cons␣` | Telex | - | `the␣pros␣and␣cons␣` |
| 461 | `15␣mins␣` | Telex | - | `15␣mins␣` |
| 462 | `CORS␣` | Telex | - | `CORS␣` |
| 463 | `Los␣Angeles␣` | Telex | - | `Los␣Angeles␣` |
| 464 | `Lama␣` | Telex | - | `Lâm␣` |

### AF. Words of the generated list, and code

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 465 | `terraform␣` | Telex | - | `terraform␣` |
| 466 | `assignee␣` | Telex | - | `assignee␣` |
| 467 | `the␣chess␣` | Telex | - | `the␣chess␣` |
| 468 | `if␣err␣!=␣nil␣{␣return␣err␣}` | Telex | - | `if␣err␣!=␣nil␣{␣return␣err␣}` |
| 469 | `arr[0]␣=␣curr⏎` | Telex | - | `arr[0]␣=␣curr⏎` |
| 470 | `IRR␣` | Telex | - | `IRR␣` |
| 471 | `buss␣` | Telex | - | `bus␣` |
| 472 | `anh.gif␣` | Telex | - | `anh.gif␣` |
| 473 | `gif␣` | Telex | - | `gì␣` |
| 474 | `nginx.conf␣` | Telex | - | `nginx.conf␣` |
| 475 | `conf␣` | Telex | - | `còn␣` |
| 476 | `xong.Roofi␣` | Telex | - | `xong.Rồi␣` |
| 477 | `wifi␣` | Telex | standaloneW | `wifi␣` |
| 478 | `maatj␣khaaur␣WiFi␣` | Telex | standaloneW | `mật␣khẩu␣WiFi␣` |
| 479 | `w3schools␣` | Telex | standaloneW | `w3schools␣` |
| 480 | `w/o␣` | Telex | standaloneW | `w/o␣` |
| 481 | `thees␣w?` | Telex | standaloneW | `thế␣ư?` |
| 482 | `wrong␣` | Telex | standaloneW | `wrong␣` |
| 483 | `SW␣PHAMJ␣` | Telex | standaloneW | `SƯ␣PHẠM␣` |

### AG. Addresses and paths

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 484 | `vaof␣https://docs.google.com/a␣` | Telex | - | `vào␣https://docs.google.com/a␣` |
| 485 | `vaof␣https://a.com/docs/taxi␣vaf␣` | Telex | - | `vào␣https://a.com/docs/taxi␣và␣` |
| 486 | `https://cos.vn␣cos␣` | Telex | - | `https://cos.vn␣có␣` |
| 487 | `laf␣/etc/nginx/conf.d␣` | Telex | - | `là␣/etc/nginx/conf.d␣` |
| 488 | `vaf␣~/docs␣` | Telex | - | `và␣~/docs␣` |
| 489 | `vaf/car␣` | Telex | - | `và/cả␣` |
| 490 | `//car␣` | Telex | - | `//car␣` |

### AH. Sentences and names

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 491 | `nongs␣quas.␣Too␣phowr␣` | Telex | - | `nóng␣quá.␣Tô␣phở␣` |
| 492 | `rooif!␣This␣sinh␣` | Telex | - | `rồi!␣Thí␣sinh␣` |
| 493 | `rooif⏎this␣` | Telex | - | `rồi⏎this␣` |
| 494 | `the␣end.␣Car␣` | Telex | - | `the␣end.␣Cả␣` |
| 495 | `Too␣Laam␣` | Telex | - | `Tô␣Lâm␣` |
| 496 | `me␣too␣` | Telex | - | `me␣too␣` |
| 497 | `Lungs␣tungs␣` | Telex | - | `Lúng␣túng␣` |
| 498 | `Traf␣My␣last␣` | Telex | - | `Trà␣My␣lát␣` |
| 499 | `My␣car␣` | Telex | - | `My␣car␣` |
| 500 | `lafm␣my␣car␣` | Telex | - | `làm␣my␣car␣` |

### AI. The horn of ươ typed twice

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 501 | `nguwoiwf` | Telex | - | `người` |
| 502 | `luwotwj` | Telex | - | `lượt` |
| 503 | `nguwoiww` | Telex | - | `nguoiw` |
| 504 | `nguwowiw` | Telex | - | `nguoiw` |
| 505 | `ngu7oi72` | VNI | - | `người` |
| 506 | `d9u7ong72` | VNI | - | `đường` |

### AJ. VNI names, codes and numbers

| # | Keys | Method | Options | Expected |
|---|---|---|---|---|
| 507 | `gia61y␣A4␣` | VNI | - | `giấy␣A4␣` |
| 508 | `lo7p1␣12A1␣` | VNI | - | `lớp␣12A1␣` |
| 509 | `lo7p1␣A1␣` | VNI | - | `lớp␣A1␣` |
| 510 | `cha6u␣A1␣` | VNI | - | `châu␣Á␣` |
| 511 | `nha2␣A12␣` | VNI | - | `nhà␣A12␣` |
| 512 | `nha2␣a2?` | VNI | - | `nhà␣à?` |
| 513 | `U17␣` | VNI | - | `U17␣` |
| 514 | `U21␣` | VNI | - | `U21␣` |
| 515 | `U22␣` | VNI | - | `U22␣` |
| 516 | `Core␣i5␣` | VNI | - | `Core␣i5␣` |
| 517 | `SO2␣` | VNI | - | `SO2␣` |
| 518 | `so2␣` | VNI | - | `sò␣` |
| 519 | `O73␣d9a6y␣` | VNI | - | `Ở␣đây␣` |
| 520 | `O6␣to6␣` | VNI | - | `Ô␣tô␣` |
| 521 | `A2,` | VNI | - | `À,` |
| 522 | `Y1␣` | VNI | - | `Ý␣` |
| 523 | `U72␣` | VNI | - | `Ừ␣` |
| 524 | `50d9␣` | VNI | - | `50đ␣` |
| 525 | `10ta61n␣` | VNI | - | `10tấn␣` |
| 526 | `thang11/2024␣` | VNI | - | `thang11/2024␣` |
| 527 | `phong22␣` | VNI | - | `phong22␣` |
| 528 | `phong122␣` | VNI | - | `phong122␣` |
| 529 | `tie6ng11␣` | VNI | - | `tiêng1␣` |
| 530 | `hoa12@gmail.com␣` | VNI | - | `hoa12@gmail.com␣` |
| 531 | `hoa.an2@gmail.com␣` | VNI | - | `hoa.an2@gmail.com␣` |
| 532 | `user_hoa1␣` | VNI | - | `user_hoa1␣` |
| 533 | `lan88@gmail.com␣` | VNI | - | `lan88@gmail.com␣` |
| 534 | `thang11␣` | VNI | restore .illegalOnly | `thang1␣` |
| 535 | `A4␣` | VNI | restore .illegalOnly | `Ã␣` |

### Worked traces

- **`hoacwj`:** `h o a c` is plausible. `w` scans from the right: `a` takes a breve, `hoăc` is a prefix. `j`: nặng with a stop coda is allowed. Tone rule 1 puts it on ă: `hoặc`.
- **`thuowng`:** `w` on the open pair after `th` gives `thuơ`. `n` follows the pair, so both get a horn: `thươn`, then `thương`.
- **`windows`:** `w` has no target and is a plain letter. `wi` is not a prefix: phase `raw`.
- **`necessary␣`:** `nece` gives `nêc`, `s` gives `nếc`, the second `s` undoes the tone (`nêcs`), `a` is a different key, so the literal text `necesa...` follows. At the space rule 7 restores `necessary`.
- **`banana`:** `bana` gives `bân`; `n` stretches to `bânn`; `a` differs, so the word is raw: `banana`.
- **`chuws⌫ajk`:** Backspace drops `u`, `w` and, with no vowel left, `s`. The keys are `ch`. `aj` gives `chạ`; `k` is not plausible, so raw: `chajk`.
- **`tieesngw⌫␣`:** `w` has no use and the word is raw. Backspace removes it and holds the word raw: `tieesng`. The space composes `tieesng`, which is complete, so rule 14 commits `tiếng`.
- **`this␣⌫s`:** the space commits `this` by verdict, pinned raw. Backspace reopens it, and `s` appends: `thiss`.
- **`lafm␣this␣`:** `làm` makes the last word Vietnamese, so `.preferEnglish` keeps `thí`.

## 14. Properties to test

1. **Purity:** for a word that is not pinned, reopened or held raw and has no held keys and no capital moved next to a small letter by Backspace (9.1), `currentText == compose(currentKeys).text` after every call.
2. **Screen equality:** in a simulated host the screen always ends with `currentText`. Fuzz with letters, digits, held keys, keypad digits, separators, Backspace and flip.
3. **Coverage:** every syllable of 12.4 with every allowed tone, typed with marks next to their letters, composes to itself with both methods. The only exception is the plain `oo` rimes in Telex, which need a third `o`.
4. **No false restore:** with a lexicon that returns nil and false, no syllable of 12.4 typed that way is changed by a space. With `CoreLexicon`, the syllables that are changed form a reviewed snapshot: 125 in Telex without context, 73 after `anh`, and 6 in VNI. A change to the lexicon must show up as a change to this list.
5. **Backspace:** in every state of a word, `currentText` gets exactly one character shorter, and a host that lets the app delete ends with the same length. On a composed legal syllable, each Backspace removes exactly one base letter, until the word is empty.
6. **Exact restore:** whenever 8.1 commits `raw`, it equals the typed keys, including case.
7. **Sequence independence:** the result for a word depends only on its keys, the options, the lexicon, `learned`, the context, the pin, `adjacent`, the boundary character and which keys were held or came from the keypad.

## 15. Performance

| Measure | Target |
|---|---|
| one call to any method, release build, p99 | under 50 µs |
| median `handle` | under 5 µs |
| first use, building the tables | under 50 ms, done before the first key |
| blocking work, I/O, locks | none |

The unoptimised reference engine, using string sets, measured a median of 0.8 µs and a p99 of 1.6 µs per `handle` on the development Mac in a release build, and about 10 ms to build the tables. Cost grows linearly with word length, and there is no length limit.

`Engine` is a value type and `Sendable`. Use one per text client.

## 16. Known limits

- Words legal in both languages can be decided wrongly, mostly the first word of a text or line (`As hậu`, `Rest quá`). The flip key is the answer.
- English words flicker while being typed: `this` shows `thí` until the space, and `user` shows `ủe` after the `r`.
- After a boundary the engine cannot use what follows. `car.color` commits `cả` at the dot, and `xem docs.google.com` without `https://` commits `dóc`.
- `.english` words hide a rare Vietnamese form (`típ`, `sên`, `cót` typed `cost`), and some listed English words turn Vietnamese after a Vietnamese word (`xem docs`). The flip key fixes both, and the host can remember it.
- Names that are also syllables (`Maya`, `Lee`, `Laos`) become `Mây`, `Lê`, `Láo` unless flipped.
- With `standaloneW`, `SW` gives `SƯ`, which headings need (`SW PHAMJ`).
- After Backspace on a raw word the composition appears only with the next key (9.1).
- Typing a tone that cannot apply turns the word raw: `cafts` must be fixed with Backspace, not by typing the right tone after it.
- Dialect or foreign spellings outside section 12 show raw keys. Add syllables to the exception list in 12.3 when they are reported.
- Not in this version: text shortcuts, auto-capitalisation, VIQR, bracket keys, learning inside the engine.
