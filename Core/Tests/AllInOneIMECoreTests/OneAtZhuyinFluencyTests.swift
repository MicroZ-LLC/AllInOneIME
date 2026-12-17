import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// One @ typed in Zhuyin (#298) on rime-bopomofo as librime runs it: its fluency editor (ZhuyinSchemaTests, on the real
/// librime), whose Space is a key of Zhuyin's (the first tone after a syllable without one; after a tone it picks, and
/// on a pick takes it back) and whose picks put nothing in: what is picked stays in the line until ⏎.
@Suite(MacTerms())
struct OneAtZhuyinFluencyTests {
    /// rime-bopomofo's `bopomofo` schema on the Standard (Daqian) keys with its `fluency_editor`, as librime has it: a key
    /// that starts a syllable or a tone after a key that isn't one (Space ˉ too) goes on with the reading; Space after a
    /// tone picks the candidate highlighted, and Space on a pick takes it back, its highlight where it was; ⇧1–⇧0 pick by
    /// place, a tone typed or not; a pick (Space, ⇧1–⇧0, `selectCandidate`) stays composed, shown in the line in its characters, the rest composed after it with candidates
    /// of its own (none once all is picked); ⏎ and `commitComposition` put it all in, the open part as highlighted.
    final class FluencyBopomofoEngine: PinyinEngine {
        static let keys = Array("1qaz2wsxedcrfv5tgbyhnujm8ik,9ol.0p;/- 6347")
        static let symbols = Array("ㄅㄆㄇㄈㄉㄊㄋㄌㄍㄎㄏㄐㄑㄒㄓㄔㄕㄖㄗㄘㄙㄧㄨㄩㄚㄛㄜㄝㄞㄟㄠㄡㄢㄣㄤㄥㄦˉˊˇˋ˙")
        static let tones = Set(" 6347")
        /// ⇧1–⇧0, as librime gets them (the shifted characters, with Shift).
        static let picks = Array("!@#$%^&*()")

        var dictionary: [String: [String]] = [
            "su3cl3": ["你好", "妳好"],
            "su3cl": ["你好", "妳好"],
            "su3cl ": ["你蒿"],
            "g4r,4": ["世界", "視界"],
            "-6": ["兒", "而"],
            "-t": ["兒吃"],
        ]
        /// Every Space librime was given while something was composed.
        private(set) var spaces = 0
        private var picked: [(keys: String, text: String)] = []
        private var open = ""
        private var highlighted = 0
        private var commit: String?
        private var ascii = false

        func selectSchema(_ id: String) -> Bool { true }

        /// The candidates of the open part and how many of its keys a pick uses up: the longest reading it starts with.
        private func menu() -> (words: [String], length: Int) {
            guard !open.isEmpty else { return ([], 0) }
            for n in stride(from: open.count, to: 0, by: -1) {
                if let words = dictionary[String(open.prefix(n))] { return (words, n) }
            }
            return ([], 0)
        }

        private var composing: Bool { !picked.isEmpty || !open.isEmpty }

        /// What ⏎ puts in: the picks, then the open part as highlighted (keys no reading covers as Bopomofo).
        private var text: String {
            let (words, length) = menu()
            let rest = words.indices.contains(highlighted) ? words[highlighted] + Self.bopomofo(open.dropFirst(length))
                : Self.bopomofo(Substring(open))
            return picked.map(\.text).joined() + rest
        }

        static func bopomofo(_ keys: Substring) -> String {
            String(keys.map { key in Self.keys.firstIndex(of: key).map { Self.symbols[$0] } ?? key })
        }

        func processKey(_ keycode: Int32, mask: Int32) -> Bool {
            if ascii { return false }
            if keycode == RimeKey.space, composing { spaces += 1 }
            if mask == 0, (0x20..<0x7F).contains(keycode), let scalar = Unicode.Scalar(UInt32(keycode)) {
                let c = Character(scalar)
                let toneGoesOn = !open.isEmpty && open.last.map { !Self.tones.contains($0) } == true
                if PinyinScheme.zhuyinInitials.contains(c) || Self.tones.contains(c) && toneGoesOn {
                    open.append(c)
                    highlighted = 0
                    return true
                }
                if c == " ", !open.isEmpty { return pick(highlighted) }
                if c == " ", let last = picked.popLast() {
                    // Taken back: the reading open again, the candidate picked highlighted.
                    open = last.keys
                    highlighted = menu().words.firstIndex(of: last.text) ?? 0
                    return true
                }
            }
            if mask == RimeKey.shiftMask, !open.isEmpty, let scalar = Unicode.Scalar(UInt32(keycode)),
               let place = Self.picks.firstIndex(of: Character(scalar)) { return pick(place) }
            guard composing else { return false }
            switch keycode {
            case RimeKey.returnKey:
                commit = text
                clearComposition()
            case RimeKey.escape:
                clearComposition()
            case RimeKey.down:
                highlighted = min(highlighted + 1, max(menu().words.count - 1, 0))
            case RimeKey.up:
                highlighted = max(highlighted - 1, 0)
            default:
                break
            }
            return true
        }

        private func pick(_ index: Int) -> Bool {
            let (words, length) = menu()
            guard words.indices.contains(index) else { return true }
            picked.append((String(open.prefix(length)), words[index]))
            open.removeFirst(length)
            highlighted = 0
            return true
        }

        func takeCommit() -> String? { defer { commit = nil }; return commit }
        func snapshot() -> EngineSnapshot {
            let line = picked.map(\.text).joined() + Self.bopomofo(Substring(open))
            return EngineSnapshot(isComposing: composing, preedit: line, cursor: line.count,
                                  candidates: menu().words.enumerated().map { EngineCandidate(label: "⇧\($0.offset + 1)", text: $0.element) },
                                  highlighted: highlighted, isAsciiMode: ascii)
        }
        func selectCandidate(onPage index: Int) -> Bool { pick(index) }
        func commitComposition() -> String? {
            guard composing else { return nil }
            defer { clearComposition() }
            return text
        }
        var rawInput: String { picked.map(\.keys).joined() + open }
        func clearComposition() { (picked, open, highlighted) = ([], "", 0) }
        func setAsciiMode(_ on: Bool) { ascii = on }
    }

    func composer() -> (Composer, FluencyBopomofoEngine) {
        let engine = FluencyBopomofoEngine()
        let c = Composer(engine: engine, actionKey: .enter)
        c.commands = Command.builtins
        c.pinyinScheme = .zhuyin
        return (c, engine)
    }

    /// ⇧ and a digit (⇧1: `place` 1), which picks the candidate at that place.
    static func shiftDigit(_ place: Int) -> KeyEvent {
        let digit = String(place % 10), shifted = String(FluencyBopomofoEngine.picks[(place + 9) % 10])
        return KeyEvent(keyCode: 0, characters: shifted, charactersIgnoringModifiers: digit, modifiers: .shift)
    }

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == "@" ? FakeHost.at : ch == " " ? spaceKey : k(String(ch))) }
    }

    /// A text field typing Chinese in Zhuyin (Settings → Chinese typing → Zhuyin) on `engine`.
    func field(_ engine: FluencyBopomofoEngine) -> FakeHost {
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.pinyinScheme = PinyinScheme.zhuyin.rawValue
        let fixed = config
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(engine) }
        services.englishDictionary = { EnglishDictionary([]) }
        let host = FakeHost(services: services)
        host.focus()
        return host
    }

    /// ⏎ on a row takes the text the rows showed, converted as ⏎ converts Zhuyin: a reading whose last tone is left out
    /// (ㄋㄧˇ ㄏㄠ, which rime-bopomofo allows) isn't given Space's first tone (ㄏㄠˉ 蒿), and the candidate moved to with
    /// → (妳好) is the one that goes. Space, a key of Zhuyin's, is never pressed for it.
    @Test func aRowTakesTheTextShownWithoutPressingSpace() {
        let (c, engine) = composer()
        type("@su3cl", c)
        #expect(c.oneAt?.text == "你好", "\(String(describing: c.oneAt))")
        _ = c.handleKeyDown(enterKey)
        #expect(c.draft.hasSuffix(" 你好") && !engine.snapshot().isComposing, "\(c.draft)")
        #expect(engine.spaces == 0, "\(engine.spaces) Spaces")

        let (moved, other) = composer()
        type("@su3cl3", moved)
        _ = moved.handleKeyDown(FakeHost.right)
        #expect(moved.oneAt?.text == "妳好", "\(String(describing: moved.oneAt))")
        _ = moved.handleKeyDown(enterKey)
        #expect(moved.draft.hasSuffix(" 妳好"), "\(moved.draft)")
        #expect(other.spaces == 0, "\(other.spaces) Spaces")
    }

    /// Space after a tone picks, and the pick stays composed (nothing goes in before ⏎): the rows are for what is picked,
    /// not for the keys typed; the next reading goes on after it, the rows for both; ⏎ on a row takes both.
    @Test func aPickStillComposedIsTheTextTheRowsAreFor() {
        let (c, engine) = composer()
        type("@su3cl3", c)
        _ = c.handleKeyDown(FakeHost.right)  // 妳好
        _ = c.handleKeyDown(spaceKey)
        #expect(engine.rawInput == "su3cl3" && c.engineState.isComposing && c.engineState.candidates.isEmpty)
        #expect(c.draft == "@" && c.oneAt?.text == "妳好", "\(c.draft) \(String(describing: c.oneAt))")
        type("g4r,4", c)  // ㄕˋ ㄐㄝˋ
        #expect(engine.rawInput == "su3cl3g4r,4" && c.oneAt?.text == "妳好世界", "\(String(describing: c.oneAt))")
        _ = c.handleKeyDown(enterKey)
        #expect(c.draft.hasSuffix(" 妳好世界"), "\(c.draft)")
    }

    /// With all of it picked there are no candidates: the panel shows no candidates line (nor its "Space picks" hint).
    @Test func noCandidatesLineOnceAllIsPicked() throws {
        let engine = FluencyBopomofoEngine()
        let host = field(engine)
        host.type("@su3cl3")
        #expect(host.panel?.candidates?.contains("你好") == true)
        host.press(FakeHost.space)
        #expect(engine.rawInput == "su3cl3" && host.composer.oneAt?.text == "你好" && host.document.isEmpty)
        #expect(host.panel?.candidates == nil, "\(String(describing: host.panel?.candidates))")
        #expect(host.panel?.candidatesHint == nil)
        #expect(try #require(host.panel).rows.isEmpty == false)
    }

    /// Keys of Zhuyin's that aren't letters (- ㄦ, ; ㄤ, Space's first tone) make what is composed no command's name:
    /// `@-t` (ㄦㄔ) lists no command by "t", and Space after `@j s` (ㄨˉ ㄋ) is the first tone, not @js picked.
    @Test func zhuyinKeysThatArentLettersNameNoCommand() {
        let (c, engine) = composer()
        type("@-t", c)
        #expect(engine.rawInput == "-t" && c.oneAt?.letters == nil, "\(String(describing: c.oneAt))")
        #expect(!c.oneAtRows.contains(.command(.translate)), "\(c.oneAtRows.map(\.id))")

        let (spaced, other) = composer()
        type("@j s", spaced)
        #expect(other.rawInput == "j s" && spaced.oneAt?.letters == nil, "\(String(describing: spaced.oneAt))")
        _ = spaced.handleKeyDown(spaceKey)
        #expect(spaced.draft == "@" && other.rawInput == "j s ", "\(spaced.draft) | \(other.rawInput)")
    }

    /// While the selection is read after "@" (the Mac's Accessibility), a Zhuyin key that is a mark (- ㄦ, , ㄝ, . ㄡ,
    /// / ㄥ, ; ㄤ) only edits the draft, as a letter does: the read is still awaited and the selection joins the list.
    @Test func zhuyinMarksEditTheDraftWhileTheSelectionIsRead() {
        for mark in ["-", ",", ".", "/", ";"] {
            let engine = FluencyBopomofoEngine()
            let host = field(engine)
            host.document = "hello there"
            host.selection = 0..<11
            host.selectionReadsWait = true
            var told = host.context
            told.selection = nil
            told.selectionFollows = true
            told.beforeCaret = .unknown
            host.press(FakeHost.at, with: told)
            #expect(host.composer.selectionPending, "\(mark)")
            host.type(mark)
            #expect(engine.rawInput == mark, "\(mark): \(engine.rawInput)")
            #expect(host.composer.selectionPending, "\(mark): the read still awaited")
            host.answerFieldReads()
            #expect(host.composer.selection?.text == "hello there", "\(mark): \(String(describing: host.composer.selection))")
        }
    }

    /// What is picked is no command's name, its keys still composed though (#298 review): `@j` ⇧1 (無) then `s` (ㄋ)
    /// lists no `@js`, and Space after it is ㄋ's first tone, the pick kept; `@i` ⇧1 (喔) then `m` (ㄩ) isn't `@improve`'s
    /// name either.
    @Test func whatIsPickedNamesNoCommand() {
        let (c, engine) = composer()
        engine.dictionary["j"] = ["無", "五"]
        engine.dictionary["s"] = ["呢", "那"]
        type("@j", c)
        _ = c.handleKeyDown(Self.shiftDigit(1))
        type("s", c)
        #expect(engine.rawInput == "js" && c.oneAt?.text == "無呢", "\(engine.rawInput) \(String(describing: c.oneAt))")
        #expect(c.oneAt?.letters == nil, "\(String(describing: c.oneAt))")
        #expect(!c.oneAtRows.contains(.command(.js)), "\(c.oneAtRows.map(\.id))")
        _ = c.handleKeyDown(spaceKey)
        #expect(c.draft == "@" && engine.rawInput == "js " && c.oneAt?.text.hasPrefix("無") == true,
                "\(c.draft) | \(engine.rawInput) | \(String(describing: c.oneAt))")

        let (other, its) = composer()
        its.dictionary["i"] = ["喔"]
        its.dictionary["m"] = ["魚"]
        type("@i", other)
        _ = other.handleKeyDown(Self.shiftDigit(1))
        type("m", other)
        #expect(its.rawInput == "im" && other.oneAt?.text == "喔魚", "\(its.rawInput) \(String(describing: other.oneAt))")
        #expect(other.oneAt?.letters == nil && !other.oneAtRows.contains(.command(.improve)), "\(other.oneAtRows.map(\.id))")
    }

    /// A digit after a pick is Zhuyin's (a tone, an initial), not a name going on (`@base64`): `@b` ⇧1 (日) then `ase6`
    /// keeps 日 composed, the 6 a tone. Nothing picked, the digit still goes on the name.
    @Test func aDigitAfterAPickIsZhuyins() {
        let (c, engine) = composer()
        c.commands = Command.builtins + [Command(name: "base64", kind: .run)]
        engine.dictionary["b"] = ["日"]
        type("@b", c)
        _ = c.handleKeyDown(Self.shiftDigit(1))
        type("ase6", c)
        #expect(c.draft == "@" && engine.rawInput == "base6", "\(c.draft) | \(engine.rawInput)")
        #expect(c.oneAt?.text.hasPrefix("日") == true, "\(String(describing: c.oneAt))")

        let (named, its) = composer()
        named.commands = Command.builtins + [Command(name: "base64", kind: .run)]
        type("@base6", named)
        #expect(named.draft == "@base6" && its.rawInput.isEmpty, "\(named.draft) | \(its.rawInput)")
    }

    /// All of it picked, nothing left to pick (Zhuyin's picks stay composed until ⏎), the text is settled as pinyin's is
    /// once Space has put it in: Spotlight's names are looked for it (`oneAtFileQuery`); not while a reading is open.
    @Test func allPickedLooksForFiles() {
        let (c, engine) = composer()
        engine.dictionary["1l4el4"] = ["報告", "抱告"]
        type("@1l4el4", c)
        #expect(c.oneAt?.text == "報告" && c.oneAtFileQuery == nil, "\(String(describing: c.oneAt))")
        _ = c.handleKeyDown(spaceKey)
        #expect(c.engineState.isComposing && c.engineState.candidates.isEmpty && c.oneAt?.text == "報告")
        #expect(c.oneAtFileQuery == "報告", "\(String(describing: c.oneAtFileQuery))")
    }

    /// All of it picked, nothing left to pick: the keys under the list say no "Space picks a word" (Space takes the pick
    /// back), as the candidates line is gone; Esc still gives the keys back.
    @Test func noSpacePicksOnceAllIsPicked() async {
        await withInterfaceLanguage("en") {
            let (c, engine) = composer()
            type("@su3cl3", c)
            let presenter = PanelPresenter(config: .default, language: "en")
            #expect(presenter.model(for: c).footer.contains("Space picks a word"), "\(presenter.model(for: c).footer)")
            _ = c.handleKeyDown(spaceKey)
            #expect(engine.rawInput == "su3cl3" && c.engineState.isComposing && c.engineState.candidates.isEmpty)
            let model = presenter.model(for: c)
            #expect(!model.footer.contains("Space"), "\(model.footer)")
            #expect(model.hints.contains { $0.key == "Esc" }, "\(model.hints)")
        }
    }
}
