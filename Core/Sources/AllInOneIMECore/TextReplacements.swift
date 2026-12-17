import Foundation

/// The Mac's Text Replacements (System Settings > Keyboard > Text Replacements, `SessionServices.textReplacements`) as
/// level one offers them (#249): those whose shortcut is letters only (ASCII), with a phrase that isn't empty, isn't the
/// shortcut itself and is no longer than a note (`Composer.maxNoteLength`), found by the shortcut's letters in any case.
/// In memory, for one composition: never logged, learned or written anywhere.
public struct TextReplacements: Sendable {
    private struct Entry: Sendable {
        let shortcut: String
        let phrase: String
    }

    /// The phrases by their shortcut's letters in lower case, each with its shortcut as written (sorted: the same one
    /// first every time).
    private let byLetters: [String: [Entry]]

    /// `list`: shortcut to phrase, as the shell read it.
    public init(_ list: [String: String]) {
        var byLetters: [String: [Entry]] = [:]
        for (shortcut, phrase) in list where Self.offers(shortcut, phrase) {
            byLetters[shortcut.lowercased(), default: []].append(Entry(shortcut: shortcut, phrase: phrase))
        }
        self.byLetters = byLetters.mapValues { $0.sorted { $0.shortcut < $1.shortcut } }
    }

    /// Whether a replacement is offered at all.
    static func offers(_ shortcut: String, _ phrase: String) -> Bool {
        !shortcut.isEmpty && shortcut.allSatisfy { $0.isASCII && $0.isLetter }
            && !phrase.isEmpty && phrase != shortcut && phrase.count <= Composer.maxNoteLength
    }

    /// The phrase whose shortcut is `typed` (the keys typed), case aside: of several the same but for case, the one
    /// written as typed, else the first. Nil: none.
    public func phrase(for typed: String) -> String? {
        guard !byLetters.isEmpty, let entries = byLetters[typed.lowercased()] else { return nil }
        return (entries.first { $0.shortcut == typed } ?? entries.first)?.phrase
    }
}

/// Level one's engine as shown (`EnglishWordsEngine`, the words among librime's candidates) with the Mac's Text
/// Replacements among its candidates (#249), for every way of typing Chinese alike. The list is read once a composition
/// starts (`read`, on its first key), never on the keys after it: a change in System Settings shows from the next
/// composition. While the keys composed (`rawInput`: the letters typed, Zhuyin's and Wubi's keys as pressed) are a
/// shortcut, case aside, with nothing of them picked yet, the caret at their end and the first page shown, its phrase
/// is a candidate: second when the engine has candidates of its own (its first stays chosen), else first. Its row shows
/// it on one line, shortened (`SessionText.selectionPreview`).
///
/// Picked as any candidate is (its number, a click, Return or Tab while it is chosen; Space while it is chosen: the
/// first, or moved onto), the whole phrase goes in, its lines kept, and the composition is cleared: the engine is given
/// no pick and commits nothing, so nothing is learned. With the highlight moved onto it, a punctuation key, "[" and "]"
/// put it in as they put in the engine's candidate highlighted (Apple's Pinyin's way): the whole phrase, then the key's
/// mark, the engine's with nothing composed; but in full pinyin and Shuangpin "[" and "]" put in a phrase in Chinese's
/// first or last character alone, as rime-ice's do with its own (`character`). Nothing puts it in by itself: where it
/// is first, unmoved onto, a punctuation key and Shift are the engine's, as without it, and so is the composition put
/// in another way (the action key, the field left) unless the highlight was moved onto it. The rows after it are numbered one on, picked by those numbers
/// (Zhuyin's ⇧ and a digit: its digits type); where the engine numbers its rows otherwise, they keep their labels and
/// the phrase has none. It can't be removed (⌃⌦, a right-click): it is the Mac's. Main thread only, as the engine.
public final class TextReplacementsEngine: PinyinEngine {
    public let base: EnglishWordsEngine
    /// The Mac's list now; empty while it is off.
    private let read: () -> [String: String]
    /// The list read as the composition started; nil until one has.
    private var list: TextReplacements?
    /// The highlight moved onto the phrase (↓ from the first row, ↑ from the one after it).
    private var chosen = false
    /// The phrase picked, for `takeCommit`.
    private var picked: String?

    init(base: EnglishWordsEngine, read: @escaping () -> [String: String]) {
        self.base = base
        self.read = read
    }

    public var language: Language { base.language }
    public var rawInput: String { base.rawInput }

    // MARK: The page

    /// The phrase shown, its place on the page, the engine's page and how the rows are numbered.
    private struct Shown {
        let phrase: String
        let place: Int
        let snap: EngineSnapshot
        let keys: PickKeys
        /// The phrase is the row highlighted.
        func highlighted(_ chosen: Bool) -> Bool { chosen || place == 0 }
    }

    /// The phrase for what is composed now; nil: none shown (no shortcut, something of it picked, the caret moved back
    /// into it, another page).
    private func shown() -> Shown? {
        guard let phrase = list?.phrase(for: base.rawInput) else { return nil }
        let snap = base.snapshot()
        guard snap.isComposing, !snap.isAsciiMode, snap.pageNumber == 0, !snap.caretInside, !snap.preedit.containsHan
        else { return nil }
        return Shown(phrase: phrase, place: snap.candidates.isEmpty ? 0 : 1, snap: snap,
                     keys: PickKeys(snap.candidates, zhuyin: base.scheme == .zhuyin))
    }

    public func snapshot() -> EngineSnapshot {
        guard let shown = shown() else { return base.snapshot() }
        var snap = shown.snap
        snap.candidates.insert(EngineCandidate(label: "", text: SessionText.selectionPreview(shown.phrase)), at: shown.place)
        if shown.keys != .own {
            snap.candidates = snap.candidates.enumerated().map { place, row in
                EngineCandidate(label: shown.keys.label(place), text: row.text, comment: row.comment)
            }
        }
        let at = shown.snap.highlighted
        snap.highlighted = shown.highlighted(chosen) ? shown.place : at < shown.place ? at : at + 1
        return snap
    }

    // MARK: Keys

    public func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        // Nothing composed: a composition may start with this key, and the list is read anew once it has.
        if base.rawInput.isEmpty { (list, chosen) = (nil, false) }
        if let shown = shown(), let handled = onPage(keycode, mask: mask, shown) { return handled }
        chosen = false
        let handled = base.processKey(keycode, mask: mask)
        if list == nil, !base.rawInput.isEmpty { list = TextReplacements(read()) }
        return handled
    }

    /// A key that picks the phrase, picks a row after it by its number, or moves onto it or off it; nil: the engine's.
    private func onPage(_ keycode: Int32, mask: Int32, _ shown: Shown) -> Bool? {
        if let place = shown.keys.place(of: keycode, mask: mask) {
            if place == shown.place { return pick(shown.phrase) }
            guard place > shown.place, place - 1 < shown.snap.candidates.count,
                  let key = shown.keys.key(for: place - 1) else { return nil }
            chosen = false
            return base.processKey(key, mask: mask)
        }
        if chosen, Self.putsInBeforeItsMark(keycode, mask: mask, scheme: base.scheme) {
            if let character = Self.character(of: shown.phrase, for: keycode, mask: mask, scheme: base.scheme) {
                return pick(character)
            }
            return pick(shown.phrase, then: keycode, mask: mask)
        }
        guard mask == 0 else { return nil }
        switch keycode {
        case RimeKey.returnKey, RimeKey.tab:
            return shown.highlighted(chosen) ? pick(shown.phrase) : nil
        case RimeKey.space:
            // Zhuyin's Space is its tone key.
            return shown.highlighted(chosen) && base.scheme != .zhuyin ? pick(shown.phrase) : nil
        case RimeKey.down, RimeKey.up:
            return move(down: keycode == RimeKey.down, shown)
        default:
            return nil
        }
    }

    /// ↑ or ↓ onto the phrase, from the engine's first row or its second, or off it; nil: the engine's (its highlight
    /// moves among its own rows, its page turns). The phrase alone on the page: nowhere to go.
    private func move(down: Bool, _ shown: Shown) -> Bool? {
        guard shown.place > 0 else { return true }
        if chosen {
            // ↑: back on the first row. ↓: on the engine's second, unless its page has none (nor a page after it).
            if !down { chosen = false }
            guard down, shown.snap.candidates.count > 1 || !shown.snap.isLastPage else { return true }
            chosen = false
            return base.processKey(RimeKey.down, mask: 0)
        }
        switch (down, shown.snap.highlighted) {
        case (true, 0):
            chosen = true
            return true
        case (false, 1):
            let handled = base.processKey(RimeKey.up, mask: 0)
            chosen = base.snapshot().highlighted == 0
            return handled
        default:
            return nil
        }
    }

    /// Whether `keycode` (with `mask`) puts the candidate highlighted in before its mark, as librime does: a punctuation
    /// key, ⇧ and one (`EnglishWordsEngine.isPunctuation`), "[" or "]"; not a key the scheme types with
    /// (`PinyinScheme.typesWith`: Zhuyin's , . ; / -, the ; of Shuangpin's Microsoft, Sogou and Ziguang), which go on
    /// composing.
    static func putsInBeforeItsMark(_ keycode: Int32, mask: Int32, scheme: PinyinScheme) -> Bool {
        guard mask & ~RimeKey.shiftMask == 0 else { return false }
        return (EnglishWordsEngine.isPunctuation(keycode) || mask == 0 && EnglishWordsEngine.isBracket(keycode))
            && !scheme.typesWith(keycode, mask: mask)
    }

    /// The character of `phrase` "[" (its first) or "]" (its last) puts in, its spaces and lines aside, when the phrase
    /// is Chinese (has Han) and the scheme pinyin (full or Shuangpin; Wubi and Zhuyin put the whole phrase in, then the
    /// mark). Nil: the phrase goes in whole before the key's mark, as any candidate that isn't Chinese.
    static func character(of phrase: String, for keycode: Int32, mask: Int32, scheme: PinyinScheme) -> String? {
        guard mask == 0, EnglishWordsEngine.isBracket(keycode), scheme.isPinyin, phrase.containsHan else { return nil }
        let text = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        return (keycode == 0x5B ? text.first : text.last).map(String.init)
    }

    /// The phrase put in: what was typed for it goes, nothing of it to the engine; then `keycode`, a mark's, to the engine
    /// with nothing composed (what it puts in goes after the phrase; a key it doesn't take, English punctuation's, goes
    /// on to the field after the phrase, as after the engine's own candidate).
    private func pick(_ phrase: String, then keycode: Int32? = nil, mask: Int32 = 0) -> Bool {
        base.clearComposition()
        // What the engine put in before (nothing, as a rule) stays before the phrase.
        (picked, chosen) = ((base.takeCommit() ?? "") + phrase, false)
        guard let keycode else { return true }
        return base.processKey(keycode, mask: mask)
    }

    public func takeCommit() -> String? {
        guard let phrase = picked else { return base.takeCommit() }
        picked = nil
        return phrase + (base.takeCommit() ?? "")
    }

    public func selectCandidate(onPage index: Int) -> Bool {
        guard let shown = shown() else { return base.selectCandidate(onPage: index) }
        if index == shown.place { return pick(shown.phrase) }
        chosen = false
        return base.selectCandidate(onPage: index > shown.place ? index - 1 : index)
    }

    /// The phrase isn't removed (it is removed in System Settings); a row of the engine's is, as without it.
    public func deleteCandidate(onPage index: Int) -> Bool {
        guard let shown = shown() else { return base.deleteCandidate(onPage: index) }
        guard index != shown.place else { return false }
        chosen = false
        return base.deleteCandidate(onPage: index > shown.place ? index - 1 : index)
    }

    /// The phrase when the highlight was moved onto it, else the engine's as without it.
    public func commitComposition() -> String? {
        if chosen, let shown = shown() {
            _ = pick(shown.phrase)
            return takeCommit()
        }
        chosen = false
        return base.commitComposition()
    }

    public func placeCaret(atLetter letter: Int) -> Bool {
        chosen = false
        return base.placeCaret(atLetter: letter)
    }

    public func clearComposition() {
        chosen = false
        base.clearComposition()
    }

    public func selectSchema(_ id: String) -> Bool {
        chosen = false
        return base.selectSchema(id)
    }

    public func setRemovedCandidates(_ texts: [String]) { base.setRemovedCandidates(texts) }
    public func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
}

/// How the rows are numbered, and the keys that pick them by their number: the digits (1 … 9, 0), Zhuyin's ⇧ and a
/// digit (bopomofo's labels: its digits type), each as librime numbers its own (`own`: otherwise, a page of ten too).
enum PickKeys: Equatable {
    case digits, shiftedDigits, own

    /// Zhuyin's: the characters ⇧ and 1 … 9, 0 type (librime's key names for them).
    private static let shifted = Array("!@#$%^&*()")

    init(_ rows: [EngineCandidate], zhuyin: Bool) {
        let keys: PickKeys = zhuyin ? .shiftedDigits : .digits
        let numbered = rows.count < 10 && rows.enumerated().allSatisfy { $0.element.label == keys.label($0.offset) }
        self = numbered ? keys : .own
    }

    /// The label of the row at `place`.
    func label(_ place: Int) -> String {
        let digit = String((place + 1) % 10)
        switch self {
        case .digits: return digit
        case .shiftedDigits: return "⇧" + digit
        case .own: return ""
        }
    }

    /// The place `keycode` with `mask` picks; nil: none.
    func place(of keycode: Int32, mask: Int32) -> Int? {
        switch self {
        case .digits:
            guard mask == 0, (0x30...0x39).contains(keycode) else { return nil }
            return keycode == 0x30 ? 9 : Int(keycode - 0x31)
        case .shiftedDigits:
            guard mask == RimeKey.shiftMask, let scalar = Unicode.Scalar(UInt32(keycode)) else { return nil }
            return Self.shifted.firstIndex(of: Character(scalar))
        case .own:
            return nil
        }
    }

    /// The key that picks the engine's row at `place` (its own numbering).
    func key(for place: Int) -> Int32? {
        guard (0..<10).contains(place) else { return nil }
        switch self {
        case .digits: return place == 9 ? 0x30 : 0x31 + Int32(place)
        case .shiftedDigits: return Self.shifted[place].unicodeScalars.first.map { Int32($0.value) }
        case .own: return nil
        }
    }
}

extension Composer {
    /// `engine` as level one shows it, leaving out those removed (`removedKept`): an engine with English words among its
    /// candidates (`EnglishWordsEngine`) as it is, given them besides those it has; any other in one without words, which
    /// leaves them out all the same (an engine set without rime-ice's English dictionary, a test's); and that with the
    /// Mac's Text Replacements among them (`TextReplacementsEngine`, `textReplacements`). `LatinEngine` has no
    /// candidates.
    func shown(_ engine: PinyinEngine?) -> PinyinEngine? {
        if let level = engine as? EnglishWordsEngine {
            // librime deployed again: one removed under the engine before stays out under this one.
            let own = Set(level.removedCandidates)
            level.removedCandidates += removedKept.filter { !own.contains($0) }
            removedKept = level.removedCandidates
            return replacing(level)
        }
        guard let engine, !(engine is LatinEngine), !(engine is TextReplacementsEngine) else { return engine }
        return replacing(EnglishWordsEngine(base: engine, dictionary: EnglishDictionary([]), removedCandidates: removedKept))
    }

    private func replacing(_ level: EnglishWordsEngine) -> TextReplacementsEngine {
        TextReplacementsEngine(base: level) { [weak self] in self?.textReplacements() ?? [:] }
    }
}
