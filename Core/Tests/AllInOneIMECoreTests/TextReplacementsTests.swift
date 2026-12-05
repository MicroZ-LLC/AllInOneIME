import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// The Mac's Text Replacements among the candidates (#249) beyond the acceptance tests: Space on the phrase where it is
// first (it is the first candidate then, picked as the first is), the arrows on and off it, what isn't picked by itself,
// removing it, Zhuyin's numbers. Every shortcut and phrase is made up.

/// FakeEngine with no candidate at all for letters it doesn't know (as librime has none for keys that spell no word), and
/// what it committed: the engine learns from those.
private final class BareEngine: PinyinEngine {
    let base = FakeEngine()
    private(set) var committed: [String] = []

    private var empty: Bool { !base.input.isEmpty && base.dictionary[base.input] == nil && base.candidates() == [base.input] }

    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        if empty, keycode == RimeKey.space || (0x31...0x39).contains(keycode) { return true }  // nothing to pick
        return base.processKey(keycode, mask: mask)
    }

    func takeCommit() -> String? {
        let text = base.takeCommit()
        if let text { committed.append(text) }
        return text
    }

    func snapshot() -> EngineSnapshot {
        guard empty else { return base.snapshot() }
        return EngineSnapshot(isComposing: true, preedit: base.input, cursor: base.input.count)
    }

    func selectCandidate(onPage index: Int) -> Bool { empty ? false : base.selectCandidate(onPage: index) }
    func deleteCandidate(onPage index: Int) -> Bool { base.deleteCandidate(onPage: index) }
    func commitComposition() -> String? {
        let text = base.commitComposition()
        if let text { committed.append(text) }
        return text
    }

    var rawInput: String { base.rawInput }
    func clearComposition() { base.clearComposition() }
    func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
}

/// A text field typing Chinese, the Mac's Text Replacements `replacements`; what was removed (`removed`).
private final class Field {
    final class World: @unchecked Sendable {
        var removed: [String] = []
    }

    let host: FakeHost
    let world = World()

    init(_ replacements: [String: String], engine: PinyinEngine = FakeEngine(), vertical: Bool = true) {
        var config = Config.default
        config.uiLanguage = "en"
        config.setOrder([Language.chinese, .english])
        config.candidateLayout = vertical ? .vertical : .horizontal
        let settings = config, world = world
        var services = SessionServices(loadSettings: { settings })
        services.levelOne = { .engine(engine) }
        services.textReplacements = { replacements }
        services.removeCandidate = { world.removed.append($0) }
        host = FakeHost(services: services)
        host.focus()
    }

    var rows: [String] { host.panel?.rows.map(\.text) ?? [] }
    var highlighted: Int? { host.panel?.highlighted }

    @discardableResult
    func type(_ keys: String) -> [String] {
        host.type(keys)
        return rows
    }
}

@Suite("Text Replacements, more")
struct TextReplacementsTests {
    // MARK: Where the engine has no candidates of its own

    @Test func spacePicksItWhereItIsTheFirstCandidate() {
        let engine = BareEngine()
        let field = Field(["xyz": "Example phrase"], engine: engine)
        #expect(field.type("xyz") == ["Example phrase"])
        field.host.press(FakeHost.space)
        #expect(field.host.document == "Example phrase")
        #expect(engine.base.input.isEmpty && engine.committed.isEmpty, "\(engine.committed)")
    }

    @Test(arguments: ["Return", "Tab"])
    func theKeyThatInsertsPutsItInWhereItIsTheFirstCandidate(_ key: String) {
        let field = Field(["xyz": "Example phrase"], engine: BareEngine())
        field.type("xyz")
        field.host.press(key == "Return" ? FakeHost.enter : FakeHost.tab)
        #expect(field.host.document == "Example phrase")
    }

    @Test func aPunctuationKeyIsTheEnginesEvenWhereItIsFirst() {
        let today = Field([:], engine: BareEngine())
        today.type("xyz,")
        let field = Field(["xyz": "Example phrase"], engine: BareEngine())
        field.type("xyz,")
        #expect(field.host.document == today.host.document)
        #expect(!field.host.document.contains("Example"))
    }

    @Test func leavingTheFieldPutsInWhatItWouldWithout() {
        let today = Field([:], engine: BareEngine())
        today.type("xyz")
        today.host.send(.blur)
        let field = Field(["xyz": "Example phrase"], engine: BareEngine())
        #expect(field.type("xyz") == ["Example phrase"])
        field.host.send(.blur)
        #expect(field.host.document == today.host.document)
        #expect(!field.host.document.contains("Example"))
    }

    // MARK: The arrows

    @Test func downMovesOntoItAndOnUpBack() {
        let field = Field(["wo": "Example phrase"])
        #expect(field.type("wo") == ["我", "Example phrase", "窝"])
        field.host.press(FakeHost.down)
        #expect(field.highlighted == 1)
        field.host.press(FakeHost.down)
        #expect(field.highlighted == 2)
        field.host.press(FakeHost.space)
        #expect(field.host.document == "窝")
        field.type("wo")
        field.host.press(FakeHost.down)
        field.host.press(FakeHost.up)
        #expect(field.highlighted == 0)
        field.host.press(FakeHost.space)
        #expect(field.host.document == "窝我")
    }

    @Test func spaceOnItWhenMovedOntoPutsItIn() {
        let field = Field(["wo": "Example phrase"])
        field.type("wo")
        field.host.press(FakeHost.down)
        field.host.press(FakeHost.space)
        #expect(field.host.document == "Example phrase")
    }

    @Test func inARowTheArrowAtTheEndMovesOntoIt() {
        let field = Field(["wo": "Example phrase"], vertical: false)
        field.type("wo")
        field.host.press(FakeHost.right)
        #expect(field.highlighted == 1)
    }

    // MARK: Removing

    @Test func itCantBeRemovedTheEnginesRowsStillCan() throws {
        let field = Field(["wo": "Example phrase"])
        field.type("wo")
        field.host.send(.delete(1))
        #expect(field.rows == ["我", "Example phrase", "窝"])
        #expect(field.world.removed.isEmpty, "\(field.world.removed)")
        field.host.send(.delete(2))
        #expect(field.world.removed == ["窝"])
        #expect(!field.rows.contains("窝"), "\(field.rows)")
    }

    // MARK: The list

    @Test func whatIsOffered() {
        let list = TextReplacements(["omw": "On my way", "Omw": "On My Way", "iphone": "iPhone", "same": "same",
                                     "a1": "x", "a b": "x", "é": "x", "empty": ""])
        #expect(list.phrase(for: "omw") == "On my way")
        #expect(list.phrase(for: "Omw") == "On My Way")
        #expect(list.phrase(for: "OMW") == "On My Way", "none exact: the first by its shortcut")
        #expect(list.phrase(for: "iphone") == "iPhone", "a phrase only the case of the shortcut is offered")
        for typed in ["same", "a1", "a b", "é", "empty", "om", ""] { #expect(list.phrase(for: typed) == nil, "\(typed)") }
    }

    // MARK: Zhuyin's numbers

    /// FakeEngine typing Zhuyin: librime's bopomofo labels its rows ⇧1, ⇧2 … and picks with them; its digits type.
    private final class ZhuyinEngine: PinyinEngine {
        let base = FakeEngine()
        static let shifted = Array("!@#$%^&*()")

        func selectSchema(_ id: String) -> Bool { id == "bopomofo" }
        func processKey(_ keycode: Int32, mask: Int32) -> Bool {
            if mask == RimeKey.shiftMask, let scalar = Unicode.Scalar(UInt32(keycode)),
               let place = Self.shifted.firstIndex(of: Character(scalar)) {
                return base.selectCandidate(onPage: place)
            }
            if mask == 0, (0x30...0x39).contains(keycode), let scalar = Unicode.Scalar(UInt32(keycode)) {
                base.input.append(Character(scalar))  // ㄅ, ㄉ, a tone …
                return true
            }
            return base.processKey(keycode, mask: mask)
        }

        func takeCommit() -> String? { base.takeCommit() }
        func snapshot() -> EngineSnapshot {
            var snap = base.snapshot()
            snap.candidates = snap.candidates.map { EngineCandidate(label: "⇧" + $0.label, text: $0.text) }
            return snap
        }

        func selectCandidate(onPage index: Int) -> Bool { base.selectCandidate(onPage: index) }
        func commitComposition() -> String? { base.commitComposition() }
        var rawInput: String { base.rawInput }
        func clearComposition() { base.clearComposition() }
        func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
    }

    private static func zhuyin(_ phrase: String) -> TextReplacementsEngine {
        let level = EnglishWordsEngine(base: ZhuyinEngine(), dictionary: EnglishDictionary([]))
        _ = level.selectSchema("bopomofo")
        return TextReplacementsEngine(base: level) { ["wo": phrase] }
    }

    private static func type(_ keys: String, into engine: PinyinEngine) {
        for key in keys.unicodeScalars { _ = engine.processKey(Int32(key.value), mask: 0) }
    }

    @Test func inZhuyinTheRowsAreNumberedWithShiftAndItsDigitsType() {
        let engine = Self.zhuyin("Example phrase")
        Self.type("wo", into: engine)
        let snap = engine.snapshot()
        #expect(snap.candidates.map(\.text) == ["我", "Example phrase", "窝"])
        #expect(snap.candidates.map(\.label) == ["⇧1", "⇧2", "⇧3"])
        // A digit is a key of Zhuyin's, never a pick.
        _ = engine.processKey(0x32, mask: 0)
        #expect(engine.takeCommit() == nil)
        _ = engine.processKey(RimeKey.backSpace, mask: 0)
        #expect(engine.snapshot().candidates.count == 3)
        _ = engine.processKey(Int32(UInt8(ascii: "#")), mask: RimeKey.shiftMask)
        #expect(engine.takeCommit() == "窝")
        Self.type("wo", into: engine)
        _ = engine.processKey(Int32(UInt8(ascii: "@")), mask: RimeKey.shiftMask)
        #expect(engine.takeCommit() == "Example phrase")
    }

    @Test func rowsNumberedOtherwiseKeepTheirLabelsAndItHasNone() {
        let level = EnglishWordsEngine(base: ZhuyinEngine(), dictionary: EnglishDictionary([]))  // not Zhuyin: ⇧ isn't its
        let engine = TextReplacementsEngine(base: level) { ["wo": "Example phrase"] }
        Self.type("wo", into: engine)
        #expect(engine.snapshot().candidates.map(\.label) == ["⇧1", "", "⇧2"])
        _ = engine.processKey(Int32(UInt8(ascii: "@")), mask: RimeKey.shiftMask)  // the engine's own key: its second
        #expect(engine.takeCommit() == "窝")
    }

    // MARK: A mark with the highlight moved onto it (0.7.7)

    /// The keys that put the phrase in before their mark once the highlight is on it, as librime puts in its candidate
    /// highlighted: punctuation (⇧ and one too), "[" and "]", in every way of typing Chinese; never a key the scheme types
    /// with (Zhuyin's , . ; / -, the ; of three Shuangpin schemes), a letter, a digit, ' - = ` or a shortcut.
    @Test(arguments: PinyinScheme.allCases)
    func theKeysThatPutItInBeforeTheirMark(_ scheme: PinyinScheme) {
        func puts(_ key: String, _ mask: Int32 = 0) -> Bool {
            TextReplacementsEngine.putsInBeforeItsMark(Int32(UInt8(ascii: key.unicodeScalars.first ?? "a")), mask: mask, scheme: scheme)
        }
        let semicolonTypes: Set<PinyinScheme> = [.zhuyin, .microsoft, .sogou, .ziguang]
        for key in ["[", "]", "\\"] { #expect(puts(key), "\(scheme): \(key)") }
        for key in ["?", "!", ":", "<", ">", "\""] { #expect(puts(key, RimeKey.shiftMask), "\(scheme): ⇧\(key)") }
        for key in [",", ".", "/"] { #expect(puts(key) == (scheme != .zhuyin), "\(scheme): \(key)") }
        #expect(puts(";") == !semicolonTypes.contains(scheme), "\(scheme): ;")
        for key in ["a", "1", "'", "-", "=", "`"] { #expect(!puts(key), "\(scheme): \(key)") }
        #expect(!puts(",", RimeKey.controlMask) && !puts(",", RimeKey.releaseMask), "\(scheme): a shortcut, a release")
    }

    /// Zhuyin: moved onto the phrase, ㄝ (",") is a key of Zhuyin's, never a mark after it; "[" is: the phrase goes in,
    /// then the engine's mark, nothing of its first row.
    @Test func inZhuyinItsOwnKeysAreNoMarks() {
        let engine = Self.zhuyin("Example phrase")
        Self.type("wo", into: engine)
        _ = engine.processKey(RimeKey.down, mask: 0)
        #expect(engine.snapshot().highlighted == 1)
        _ = engine.processKey(Int32(UInt8(ascii: ",")), mask: 0)
        #expect(engine.takeCommit()?.contains("Example") != true)
        Self.type("wo", into: engine)
        _ = engine.processKey(RimeKey.down, mask: 0)
        _ = engine.processKey(0x5B, mask: 0)
        #expect(engine.takeCommit() == "Example phrase")
        #expect(engine.rawInput.isEmpty)
    }

    /// Where it is first, unmoved onto, a punctuation key stays the engine's (#249); moved onto where it is second, the
    /// phrase goes in, then the engine's mark.
    @Test func aMarkPutsItInOnlyOnceMovedOnto() {
        let engine = TextReplacementsEngine(base: EnglishWordsEngine(base: FakeEngine(), dictionary: EnglishDictionary([]))) {
            ["wo": "Example phrase"]
        }
        Self.type("wo", into: engine)
        _ = engine.processKey(Int32(UInt8(ascii: ",")), mask: 0)
        #expect(engine.takeCommit() == "我，")
        Self.type("wo", into: engine)
        _ = engine.processKey(RimeKey.down, mask: 0)
        _ = engine.processKey(Int32(UInt8(ascii: ",")), mask: 0)
        #expect(engine.takeCommit() == "Example phrase，")
        #expect(engine.rawInput.isEmpty && engine.snapshot().candidates.isEmpty)
    }

    @Test func committingTheCompositionIsTheEnginesUnlessMovedOntoIt() {
        let engine = TextReplacementsEngine(base: EnglishWordsEngine(base: FakeEngine(), dictionary: EnglishDictionary([]))) {
            ["wo": "Example phrase"]
        }
        Self.type("wo", into: engine)
        #expect(engine.commitComposition() == "我")
        Self.type("wo", into: engine)
        _ = engine.processKey(RimeKey.down, mask: 0)
        #expect(engine.commitComposition() == "Example phrase")
        #expect(engine.rawInput.isEmpty)
    }
}
