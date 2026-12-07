import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

// The pinyin line and its arrows like Apple's Pinyin – Simplified (owner's decisions, 2026-12-03, 0.7.7), with the real
// librime and rime-ice (`make deps`), written from the spec by an author other than the implementation's (AGENTS.md rule
// 11). Typing `zheshixitongpinyin` in a field's session (`FakeHost`), in a row (the default layout):
//   - The pinyin line is always split into syllables with spaces: `zhe shi xi tong pin yin` (the caret at the end).
//   - The caret at a syllable boundary: every syllable whole, `zhe shi xi| tong pin yin`.
//   - The caret INSIDE a syllable: that syllable's letters apart, the others whole: `zhe shi xi t|o n g pin yin`; the
//     candidates follow the text before the caret (这是系统 …). librime's own line runs the rest together
//     (`zhe shi xi t|ongpinyin`): that must change.
//   - → moves ONE LETTER on (at a boundary into the next syllable); ← goes to the syllable boundary before the caret (at a
//     boundary a syllable back, inside a syllable to its start). At the end → browses the candidates; at the start ←
//     does nothing; ⌘← ⌘→, ⌥← ⌥→, a click in the line, panel only (nothing marked in the field): as #242/#245.
//   - Double pinyin and Zhuyin the same where they share the code path (a syllable is what the engine's line groups;
//     Xiaohe: two keys a syllable); Wubi has no syllables: its letters as today.
//   - The panel's line and caret (`PanelModel.Input`), the composer's `markedText` and `markedCursor` agree; a click maps
//     to the right letter with the new spacing.
// The owner's decisions on the first run: "|" is where the panel draws the caret; at a boundary the caret follows the
// syllable before it, the space after it (`xi| tong`); inside a syllable the caret takes the place of the space between
// two letters (`zhe shi xi to n g pin yin`, caret 12): `line(_:caretAfter:)`. The syllables are the whole pinyin's, also
// where librime writes the part before the caret otherwise (after seven letters librime shows `z he shi x|itongpinyin`;
// the line `zhe shi x|i tong pin yin`). While the candidates are browsed the line is the whole pinyin in syllables, no
// caret. Double pinyin and Zhuyin inside a syllable: loose (the other syllables whole, the keys before the caret as the
// engine spells them); exact at the boundaries. The candidates are compared with librime's own, a session of its own
// given the same text and its caret moved there with its own ← (a letter, or a key, at a time: what librime showed on
// the Mac mini, 2026-12-03); librime's state is only read, through the panel and the composer, never set.
//
// Full pinyin with the process's librime (`RimeEngineTests`, serialized); Xiaohe, Zhuyin (Standard keys: `su3cl3ji3`,
// ㄋㄧˇ ㄏㄠˇ ㄨㄛˇ) and Wubi 86 (`wqvb`) each in a process of its own, deployed as the app deploys them. Skipped without
// the data, unless `make test` requires it. The same rules with a stand-in librime: PinyinCaretDisplayAcceptanceTests
// (Core).

enum PinyinCaretDisplayRime {
    static let typed = "zheshixitongpinyin"
    static let syllables = ["zhe", "shi", "xi", "tong", "pin", "yin"]
    static let whole = syllables.joined(separator: " ")

    typealias R = PinyinCaretRime
    static let librimeLeft: R.LibrimeKey = (RimeKey.left, 0)

    // MARK: The line as the spec draws it

    /// The panel's pinyin line for `syllables` (the whole pinyin's), the caret after `letters` of its letters: at a
    /// syllable boundary every syllable whole, the caret right after the one before it ("zhe shi xi| tong pin yin": text
    /// "zhe shi xi tong pin yin", caret 10); inside a syllable its letters apart, the caret in place of the space between
    /// the two it falls between ("zhe shi xi t|o n g pin yin": text "zhe shi xi to n g pin yin", caret 12).
    static func line(_ syllables: [String], caretAfter letters: Int) -> (text: String, caret: Int) {
        var text = "", caret = 0, seen = 0
        for syllable in syllables {
            if letters > seen && letters < seen + syllable.count {
                for (offset, letter) in syllable.enumerated() {
                    if seen + offset == letters {
                        caret = text.count
                    } else if !text.isEmpty {
                        text += " "
                    }
                    text.append(letter)
                }
            } else {
                if !text.isEmpty { text += " " }
                text += syllable
                if seen + syllable.count == letters { caret = text.count }
            }
            seen += syllable.count
        }
        return (text, letters <= 0 ? 0 : caret)
    }

    /// `text` with "|" where `caret` is (none: no caret drawn).
    static func drawn(_ text: String?, _ caret: Int?) -> String {
        guard let text else { return "nil" }
        guard let caret, caret >= 0, caret <= text.count else { return "\"\(text)\" (no caret)" }
        return "\"\(text.prefix(caret))|\(text.dropFirst(caret))\""
    }

    // MARK: The rig

    /// librime's own candidates (the first page) with its caret after `keys` of `typed`'s keys: `typed` typed into a
    /// session of its own, then its ← (a key at a time) from the end.
    static func candidates(after keys: Int, typed: String, session: () throws -> RimeSession) throws -> [String] {
        try R.librime(Array(repeating: librimeLeft, count: typed.count - keys), typed: typed, session: session).where.candidates
    }

    /// A field's session over `engine` (librime on the scheme the settings pick), `typed` typed, the candidates in a row or
    /// a column.
    final class Field {
        let host: FakeHost
        let typed: String
        let syllables: [String]
        let session: () throws -> RimeSession

        init(typed: String = PinyinCaretDisplayRime.typed, syllables: [String] = PinyinCaretDisplayRime.syllables,
             scheme: PinyinScheme = .full, horizontal: Bool = true,
             session: @escaping () throws -> RimeSession = { try RimeFixture.session() }) throws {
            var config = Config.default
            config.uiLanguage = "en"
            config.candidateLayout = horizontal ? .horizontal : .vertical
            config.inputLanguages = [.chinese, .english]
            config.defaultInput = .chinese
            config.autocomplete = false
            config.pinyinScheme = scheme.setting
            let fixed = config, rime = try session()
            var services = SessionServices(loadSettings: { fixed })
            services.levelOne = { .engine(rime) }
            host = FakeHost(services: services)
            (self.typed, self.syllables, self.session) = (typed, syllables, session)
            host.focus()
            for character in typed { host.press(key(character)) }
            try #require(host.composer.engineState.isComposing && host.composer.engine?.rawInput == typed,
                         "typed \(typed): \(host.composer.engine?.rawInput ?? "-") \(host.composer.engineState)")
        }

        var input: PanelModel.Input? { host.panel?.input }
        var shown: String { PinyinCaretDisplayRime.drawn(input?.text, input?.caret) }
        var rows: [String] { host.panel?.rows.map(\.text) ?? [] }
        var whole: String { syllables.joined(separator: " ") }
        /// The letters before librime's caret, as its line has them (full pinyin: the letters typed).
        var lettersBeforeCaret: Int {
            PinyinCaret.letters(before: host.composer.engineState.cursor, in: host.composer.engineState.preedit)
        }

        /// Presses `key`, a key of the pinyin line: taken (never the app's), nothing put in or marked in the field, the
        /// keys as typed.
        func press(_ key: KeyEvent, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(host.press(key), "\(what): taken, not the app's", sourceLocation: sourceLocation)
            #expect(host.document.isEmpty && host.marked.isEmpty && host.composer.engineState.isComposing
                        && host.composer.engine?.rawInput == typed,
                    "\(what): nothing put in (\(host.document)), the keys as typed (\(host.composer.engine?.rawInput ?? "-"))",
                    sourceLocation: sourceLocation)
        }

        /// A click in the panel's line at `index` of its text (`SessionEvent.placeCaret`).
        func click(_ index: Int) { host.send(.placeCaret(index)) }

        /// The panel and the composer show `expected`, the first candidate highlighted, the candidates librime's own for
        /// the caret after `keys` keys.
        func expect(_ expected: (text: String, caret: Int), keys: Int, _ what: String,
                    sourceLocation: SourceLocation = #_sourceLocation) throws {
            let wanted = PinyinCaretDisplayRime.drawn(expected.text, expected.caret)
            #expect(input?.text == expected.text && input?.caret == expected.caret,
                    "\(what): the line \(shown), the spec's \(wanted)", sourceLocation: sourceLocation)
            #expect(host.composer.markedText == expected.text && host.composer.markedCursor == expected.caret,
                    "\(what): the composer's \(PinyinCaretDisplayRime.drawn(host.composer.markedText, host.composer.markedCursor)), the spec's \(wanted)",
                    sourceLocation: sourceLocation)
            try expectCandidates(keys: keys, what, sourceLocation: sourceLocation)
        }

        /// The caret after `letters` letters as the spec draws it (full pinyin: a letter a key).
        func expectCaret(after letters: Int, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
            try expect(PinyinCaretDisplayRime.line(syllables, caretAfter: letters), keys: letters, what, sourceLocation: sourceLocation)
        }

        /// The caret inside a syllable, loosely (double pinyin, Zhuyin): the line before the caret is `before` (the
        /// syllables before it whole, the keys typed of this one as the engine spells them), the line after it ends with
        /// `after` (the syllables after it whole); the candidates librime's own for the caret after `keys` keys.
        func expectInside(before: String, after: String, keys: Int, _ what: String,
                          sourceLocation: SourceLocation = #_sourceLocation) throws {
            let text = input?.text ?? "", caret = input?.caret ?? -1
            #expect(caret >= 0 && caret <= text.count && String(text.prefix(caret)) == before
                        && String(text.dropFirst(max(caret, 0))).hasSuffix(after),
                    "\(what): the line \(shown), wanted \"\(before)|…\(after)\"", sourceLocation: sourceLocation)
            #expect(host.composer.markedText == text && host.composer.markedCursor == caret,
                    "\(what): the composer's \(PinyinCaretDisplayRime.drawn(host.composer.markedText, host.composer.markedCursor)), the panel's \(shown)",
                    sourceLocation: sourceLocation)
            try expectCandidates(keys: keys, what, sourceLocation: sourceLocation)
        }

        func expectCandidates(keys: Int, _ what: String, sourceLocation: SourceLocation) throws {
            let own = try PinyinCaretDisplayRime.candidates(after: keys, typed: typed, session: session)
            #expect(host.panel?.highlighted == 0 && rows == own,
                    "\(what): the candidates \(rows) (highlight \(String(describing: host.panel?.highlighted))), librime's own for the caret after \(keys) keys \(own)",
                    sourceLocation: sourceLocation)
        }

        /// The candidates are browsed: the line is the whole pinyin in syllables, no caret drawn.
        func expectBrowsing(_ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(input?.text == whole && input?.caret == nil, "\(what): the line \(shown), the whole pinyin and no caret wanted",
                    sourceLocation: sourceLocation)
            #expect(host.composer.markedText == whole, "\(what): the composer's \(host.composer.markedText)", sourceLocation: sourceLocation)
        }
    }
}

extension RimeEngineTests {
    /// In the serialized suite of the process's librime (`RimeEngineTests`), named so for `--filter PinyinCaretDisplay`.
    @Suite(.enabled(if: PinyinCaretRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    struct PinyinCaretDisplayRimeAcceptanceTests {
        typealias D = PinyinCaretDisplayRime
        typealias R = PinyinCaretRime
        static let letters = D.typed.count

        /// Typed: `zhe shi xi tong pin yin|`, the candidates all of it's (这是系统拼音 first).
        @Test func theLineIsInSyllablesWithTheCaretAtTheEnd() throws {
            let field = try D.Field()
            try field.expectCaret(after: Self.letters, "typed")
            #expect(field.rows.first == "这是系统拼音", "\(field.rows)")
        }

        /// ← from the end step by step: `pin| yin`, `tong| pin`, `xi| tong`, `shi| xi`, `zhe| shi`, `|zhe`, every syllable
        /// whole, the candidates librime's for the text before the caret; at the start ← does nothing (taken).
        @Test func leftAtABoundaryGoesASyllableBack() throws {
            let field = try D.Field()
            for letters in [15, 12, 8, 6, 3, 0] {
                field.press(R.left, "← to \(letters)")
                try field.expectCaret(after: letters, "← to the boundary after \(letters) letters")
                #expect(field.lettersBeforeCaret == letters, "librime's caret after \(field.lettersBeforeCaret) letters")
            }
            for _ in 0..<2 {
                field.press(R.left, "← at the start")
                try field.expectCaret(after: 0, "← at the start does nothing")
            }
        }

        /// From `xi| tong`, → a letter at a time: `t|o n g`, `t o|n g`, `t o n|g`, `tong|` (whole again), `p|i n` … to the
        /// end, librime's caret a letter on each time; there → browses: candidate 2, the line whole, no caret.
        @Test func rightMovesOneLetterAtATime() throws {
            let field = try D.Field()
            for _ in 0..<3 { field.press(R.left, "←") }
            try field.expectCaret(after: 8, "← ← ←")
            for letters in 9...Self.letters {
                field.press(R.right, "→ to \(letters)")
                try field.expectCaret(after: letters, "→ to after \(letters) letters")
                #expect(field.lettersBeforeCaret == letters, "librime's caret after \(field.lettersBeforeCaret) letters")
            }
            field.press(R.right, "→ at the end")
            #expect(field.host.panel?.highlighted == 1, "→ at the end: candidate 2 (\(String(describing: field.host.panel?.highlighted)))")
            field.expectBrowsing("→ at the end")
        }

        /// The caret inside `tong` (`t|o n g`): the candidates follow the text before it, 这是系统 first.
        @Test func theCandidatesFollowTheTextBeforeTheCaret() throws {
            let field = try D.Field()
            for _ in 0..<3 { field.press(R.left, "←") }
            field.press(R.right, "→ into tong")
            try field.expectCaret(after: 9, "→ into tong")
            #expect(field.rows.first == "这是系统", "t|o n g: \(field.rows)")
        }

        /// ← inside a syllable goes to its start: `t o|n g` → `xi| tong`; `x|i` → `shi| xi` (librime writes `z he shi x|`
        /// there; the line keeps the whole pinyin's syllables); `p|i n` → `tong| pin`. Then ← a syllable back.
        @Test func leftInsideASyllableGoesToItsStart() throws {
            let field = try D.Field()
            for _ in 0..<3 { field.press(R.left, "←") }
            field.press(R.right, "→")
            field.press(R.right, "→")
            try field.expectCaret(after: 10, "→ → into tong")
            field.press(R.left, "← inside tong")
            try field.expectCaret(after: 8, "← inside tong: its start")
            field.press(R.left, "← at its start")
            try field.expectCaret(after: 6, "← at a boundary: a syllable back")
            field.press(R.right, "→ into xi")
            try field.expectCaret(after: 7, "→ into xi: zhe shi x|i tong pin yin")
            field.press(R.left, "← inside xi")
            try field.expectCaret(after: 6, "← inside xi: its start")
            field.press(R.commandRight, "⌘→")
            field.press(R.left, "←")
            field.press(R.left, "←")
            field.press(R.right, "→ into pin")
            try field.expectCaret(after: 13, "→ into pin")
            field.press(R.left, "← inside pin")
            try field.expectCaret(after: 12, "← inside pin: its start")
        }

        /// While the candidates are browsed the line is the whole pinyin, no caret: at the end (→ →), and with the caret
        /// inside `tong` (↓ a page); back on candidate 1 the caret is drawn again where it was.
        @Test func whileBrowsingTheLineIsTheWholePinyin() throws {
            let field = try D.Field()
            field.press(R.right, "→ at the end")
            field.press(R.right, "→ again")
            field.expectBrowsing("→ → at the end")
            field.press(R.left, "← while browsing")
            field.press(R.left, "← while browsing")
            try field.expectCaret(after: Self.letters, "back on candidate 1")
            for _ in 0..<3 { field.press(R.left, "←") }
            field.press(R.right, "→ into tong")
            field.press(downKey, "↓ a page")
            field.expectBrowsing("↓ with the caret inside tong")
            field.press(upKey, "↑ back")
            try field.expectCaret(after: 9, "↑ back on the first page")
        }

        /// ⌘← to the start, ⌘→ to the end: from the end, and from a caret a click put inside `tong`.
        @Test func commandArrowsGoToTheStartAndTheEnd() throws {
            let field = try D.Field()
            field.press(R.commandLeft, "⌘←")
            try field.expectCaret(after: 0, "⌘← from the end")
            field.press(R.commandRight, "⌘→")
            try field.expectCaret(after: Self.letters, "⌘→ from the start")
            field.click(12)
            #expect(field.lettersBeforeCaret == 9, "a click between t and o: after \(field.lettersBeforeCaret) letters")
            field.press(R.commandLeft, "⌘← from inside tong")
            try field.expectCaret(after: 0, "⌘← from inside tong")
            field.click(13)
            field.press(R.commandRight, "⌘→ from inside tong")
            try field.expectCaret(after: Self.letters, "⌘→ from inside tong")
        }

        /// ⌥← ⌥→ keep their syllable steps (librime's own), the line whole at each: `pin|`, `tong|`, `pin|`.
        @Test func optionArrowsKeepTheirSyllableSteps() throws {
            let field = try D.Field()
            field.press(R.optionLeft, "⌥←")
            try field.expectCaret(after: 15, "⌥←")
            field.press(R.optionLeft, "⌥← again")
            try field.expectCaret(after: 12, "⌥← again")
            field.press(R.optionRight, "⌥→")
            try field.expectCaret(after: 15, "⌥→")
        }

        /// A click puts the caret between the letters of the line as shown: 12 of `zhe shi xi tong pin yin` is `t|o`; then
        /// 15 of `zhe shi xi to n g pin yin` is `n|g`; 12 of `zhe shi xi t o ng pin yin` `t|o` again; 10 (the space before
        /// `t`) `xi|`; 1 `z|h`; 0 the start; past the end the end. While browsing, a click places the caret too.
        @Test func aClickPutsTheCaretBetweenTheLettersOfTheLineShown() throws {
            let field = try D.Field()
            for (index, letters) in [(12, 9), (15, 11), (12, 9), (10, 8), (1, 1), (0, 0), (99, Self.letters)] {
                let before = field.shown
                field.click(index)
                try field.expectCaret(after: letters, "a click at \(index) of \(before)")
                #expect(field.lettersBeforeCaret == letters, "librime's caret after \(field.lettersBeforeCaret) letters")
            }
            field.press(R.right, "→ at the end")
            field.click(19)
            try field.expectCaret(after: 15, "a click at 19 while browsing")
        }

        /// In a column ← → keep turning the page (AGENTS.md rule 1); the line stays whole, the caret at the end.
        @Test func aColumnKeepsLeftAndRightForThePage() throws {
            let field = try D.Field(horizontal: false)
            field.press(R.right, "→ in a column")
            #expect(field.host.composer.engineState.pageNumber == 1, "→ in a column: the next page")
            field.press(R.left, "← in a column")
            try field.expectCaret(after: Self.letters, "← in a column: the first page again")
        }
    }
}

// MARK: - Double pinyin, Zhuyin, Wubi: each in a process of its own

enum PinyinCaretDisplayWorker {
    static let workerKey = "ALLINONEIME_PINYIN_DISPLAY_WORKER"
    static let rootKey = "ALLINONEIME_PINYIN_DISPLAY_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }
    typealias D = PinyinCaretDisplayRime
    typealias R = PinyinCaretRime

    /// Xiaohe's keys for 这是系统拼音: ve ui xi ts pb yb (zhe shi xi tong pin yin), two keys a syllable.
    static let xiaohe = "veuixitspbyb"
    /// Zhuyin's Standard keys for 你好我: su3 cl3 ji3 (ㄋㄧˇ ㄏㄠˇ ㄨㄛˇ), a key a symbol.
    static let zhuyin = "su3cl3ji3"
    static let zhuyinSyllables = ["ㄋㄧˇ", "ㄏㄠˇ", "ㄨㄛˇ"]

    static var runs: Bool {
        worker == nil && (WubiCaretRime.dataAvailable && FileManager.default.fileExists(atPath: ZhuyinSchemaTests.data.path)
            || RimeFixture.dataRequired)
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "xiaohe": { root in try start(root, scheme: .xiaohe); try doublePinyin() },
        "zhuyin": { root in try start(root, scheme: .zhuyin); try zhuyinScenario() },
        "wubi": { root in try WubiCaretRime.start(root); try wubi() },
    ]

    /// Runs `scenario` in a copy of this test process with a folder of its own, and waits for it.
    static func run(_ scenario: String) throws {
        let root = TestScratch.temporary("pinyin-display-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("worker-output.txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        let filter = "PinyinCaretDisplayRimeWorker"
        if let index = CommandLine.arguments.firstIndex(of: "--test-bundle-path"), index + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[index + 1]
            process.arguments = ["--test-bundle-path", path, "--filter", filter, path, "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", filter]
        }
        var environment = ProcessInfo.processInfo.environment
        environment[workerKey] = scenario
        environment[rootKey] = root.path
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(300)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
        let report = (try? String(contentsOf: output, encoding: .utf8)) ?? ""
        try #require(process.terminationReason == .exit && process.terminationStatus == 0, "\(scenario):\n\(report)")
        try #require(report.contains("PINYIN_DISPLAY_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(report)")
    }

    /// librime started in `root` as the app starts it with `scheme` picked: the Chinese pack, Zhuyin's data linked into it
    /// (`LanguagePackStore.linkData`), the patch and the schema list the settings write, a full check.
    static func start(_ root: URL, scheme: PinyinScheme) throws {
        let fm = FileManager.default
        let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua",
                                                             script: String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8))
        if scheme == .zhuyin {
            for name in PinyinScheme.zhuyinData { try? fm.removeItem(at: pack.appendingPathComponent(name)) }
            let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks"))
            try store.linkData(.chinesePinyin, from: ZhuyinSchemaTests.data, names: PinyinScheme.zhuyinData)
        }
        let user = root.appendingPathComponent("Rime")
        _ = try FuzzyPinyin.apply([], characters: scheme == .zhuyin ? .taiwan : .simplified, scheme: scheme,
                                  schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
        _ = try PinyinScheme.applySchemaList(scheme, userDir: user)
        try RimeService.shared.start(sharedDataDir: pack, userDataDir: user, logDir: nil, fullCheck: true,
                                     openCCDir: TraditionalChineseRimeTests.openCC)
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
    }

    /// A session of the worker's librime on `scheme`'s schema.
    static func session(_ scheme: PinyinScheme) throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema(scheme.schema), "couldn't select \(scheme.schema)")
        return session
    }

    /// Xiaohe, `veuixitspbyb`: at the end and at each boundary the line is exact (`zhe shi xi tong pin yin`, the caret
    /// after a syllable: two keys); inside a syllable (one key of it typed) loose; ← at a boundary a syllable back, inside
    /// a syllable to its start; → a key on; at the end → browses.
    static func doublePinyin() throws {
        let field = try D.Field(typed: xiaohe, scheme: .xiaohe, session: { try session(.xiaohe) })
        func boundary(_ syllables: Int, _ what: String) throws {
            let letters = D.syllables.prefix(syllables).map(\.count).reduce(0, +)
            try field.expect(D.line(D.syllables, caretAfter: letters), keys: syllables * 2, what)
        }
        try boundary(6, "Xiaohe typed")
        for syllables in [5, 4, 3] {
            field.press(R.left, "Xiaohe ← to \(syllables) syllables")
            try boundary(syllables, "Xiaohe ← at a boundary: \(syllables) syllables")
        }
        field.press(R.right, "Xiaohe → into tong")
        try field.expectInside(before: "zhe shi xi t", after: "pin yin", keys: 7, "Xiaohe → a key into tong (t)")
        #expect(field.rows.first == "这是系统", "Xiaohe t|: \(field.rows)")
        field.press(R.right, "Xiaohe → to the end of tong")
        try boundary(4, "Xiaohe → to tong's end")
        field.press(R.right, "Xiaohe → into pin")
        try field.expectInside(before: "zhe shi xi tong p", after: "yin", keys: 9, "Xiaohe → a key into pin (p)")
        field.press(R.left, "Xiaohe ← inside pin")
        try boundary(4, "Xiaohe ← inside pin: its start")
        for _ in 0..<4 { field.press(R.right, "Xiaohe → toward the end") }
        try boundary(6, "Xiaohe → → → →: the end")
        field.press(R.right, "Xiaohe → at the end")
        #expect(field.host.panel?.highlighted == 1, "Xiaohe → at the end: candidate 2")
        field.expectBrowsing("Xiaohe → at the end")
    }

    /// Zhuyin, `su3cl3ji3` (ㄋㄧˇ ㄏㄠˇ ㄨㄛˇ): at the end and the boundaries exact (three keys a syllable here), inside a
    /// syllable loose; ← at a boundary a syllable back, inside one to its start, at the start nothing; → a key on.
    static func zhuyinScenario() throws {
        let field = try D.Field(typed: zhuyin, syllables: zhuyinSyllables, scheme: .zhuyin, session: { try session(.zhuyin) })
        func boundary(_ syllables: Int, _ what: String) throws {
            try field.expect(D.line(zhuyinSyllables, caretAfter: syllables * 3), keys: syllables * 3, what)
        }
        try boundary(3, "Zhuyin typed")
        field.press(R.left, "Zhuyin ←")
        try boundary(2, "Zhuyin ← at the end: a syllable back")
        field.press(R.left, "Zhuyin ← again")
        try boundary(1, "Zhuyin ← again")
        field.press(R.right, "Zhuyin → into ㄏㄠˇ")
        try field.expectInside(before: "ㄋㄧˇ ㄏ", after: "ㄨㄛˇ", keys: 4, "Zhuyin → a key into ㄏㄠˇ")
        field.press(R.right, "Zhuyin → again")
        try field.expectInside(before: "ㄋㄧˇ ㄏㄠ", after: "ㄨㄛˇ", keys: 5, "Zhuyin → a key on")
        field.press(R.left, "Zhuyin ← inside ㄏㄠˇ")
        try boundary(1, "Zhuyin ← inside a syllable: its start")
        field.press(R.left, "Zhuyin ← to the start")
        try boundary(0, "Zhuyin ← to the start")
        field.press(R.left, "Zhuyin ← at the start")
        try boundary(0, "Zhuyin ← at the start does nothing")
        field.press(R.commandRight, "Zhuyin ⌘→")
        try boundary(3, "Zhuyin ⌘→: the end")
    }

    /// Wubi 86, `wqvb`: no syllables, its letters as today (no spaces put in), the caret a letter at a time.
    static func wubi() throws {
        let field = try D.Field(typed: WubiCaretRime.code, syllables: ["wqvb"], scheme: .wubi, session: { try WubiCaretRime.session() })
        func at(_ letters: Int, _ what: String) {
            #expect(field.input?.text == "wqvb" && field.input?.caret == letters, "\(what): the line \(field.shown), \"wqvb\" with the caret at \(letters) wanted")
            #expect(field.host.composer.markedText == "wqvb" && field.host.composer.markedCursor == letters, "\(what): the composer's")
        }
        at(4, "Wubi typed")
        field.press(R.left, "Wubi ←")
        at(3, "Wubi ←: a letter back")
        field.press(R.left, "Wubi ← again")
        at(2, "Wubi ← again")
        field.press(R.right, "Wubi →")
        at(3, "Wubi →: a letter on")
        field.click(1)
        at(1, "Wubi: a click after w")
        field.press(R.commandRight, "Wubi ⌘→")
        at(4, "Wubi ⌘→")
        field.press(R.right, "Wubi → at the end")
        #expect(field.host.panel?.highlighted == 1 && field.input?.text == "wqvb" && field.input?.caret == nil,
                "Wubi → at the end: browsing, \(field.shown)")
    }
}

@Suite(.serialized, .enabled(if: PinyinCaretDisplayWorker.worker != nil))
struct PinyinCaretDisplayRimeWorker {
    @Test func runScenario() throws {
        let scenario = try #require(PinyinCaretDisplayWorker.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[PinyinCaretDisplayWorker.rootKey]))
        let run = try #require(PinyinCaretDisplayWorker.scenarios[scenario], "unknown scenario \(scenario)")
        try run(root)
        print("PINYIN_DISPLAY_WORKER_FINISHED:\(scenario)")
    }
}

/// Double pinyin, Zhuyin and Wubi show their line by the same rules (a syllable what the engine's line groups; Wubi
/// letters, as today). Named as full pinyin's suite (`RimeEngineTests.PinyinCaretDisplayRimeAcceptanceTests`), so that
/// `--filter PinyinCaretDisplayRimeAcceptanceTests` runs both.
@Suite(.serialized, .enabled(if: PinyinCaretDisplayWorker.runs, "needs rime-ice, the Zhuyin and Wubi data and OpenCC's data (make deps)"))
struct PinyinCaretDisplayRimeAcceptanceTests {
    @Test func doublePinyinShowsSyllablesAndMovesAKeyAtATime() throws { try PinyinCaretDisplayWorker.run("xiaohe") }
    @Test func zhuyinShowsSyllablesAndMovesAKeyAtATime() throws { try PinyinCaretDisplayWorker.run("zhuyin") }
    @Test func wubiKeepsItsLetters() throws { try PinyinCaretDisplayWorker.run("wubi") }
}
