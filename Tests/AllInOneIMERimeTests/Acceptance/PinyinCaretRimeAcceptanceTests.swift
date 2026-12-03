import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

// Moving the caret in the pinyin (0.7.7, the spec PINYIN-CARET-SPEC.md), with the real librime and rime-ice (`make deps`),
// written from the spec by a separate agent; the implementer doesn't edit it (AGENTS.md rule 11). The owner typed
// `dwzdwda` (但我知道伟大 by first letters; librime shows "d w z d w da"). In a row (the default layout), full pinyin, the
// highlight on the first candidate of the first page: ← moves the caret one syllable back (what librime does with ⌥←),
// the candidates recomputed for the text before it; at the start of the pinyin ← does nothing. → with the caret inside the
// pinyin moves it forward one letter (owner, 2026-12-03, as Apple's Pinyin: librime's own →; it was a syllable, librime's
// ⌥→, before; the line it shows: PinyinCaretDisplayRimeAcceptanceTests); with the caret at the end → is the next candidate.
// While browsing (the highlight not on the first page's first) ← → move the highlight as before; ← on candidate 1 then
// moves the caret. ⌥← ⌥→ keep their syllable steps; ⌘← ⌘→ and Home End go to the start and end of the pinyin; ↑↓ turn the
// page; Space and digits pick from what the engine shows for the caret; Esc clears. In a column ← → keep turning the page.
// No key of the pinyin line goes to the app, nothing is put in on the way. Each step is checked against librime itself
// (a session of its own, given the keys the spec names). Double pinyin (Xiaohe) the same, in a process of its own
// (`PinyinCaretShuangpin`). Skipped without rime-ice's data, unless `make test` requires it.
//
// What the spec leaves as it was (Hindi, one @'s line of pills, a follow-up's pinyin) and what needs no caret of the
// engine's: PinyinCaretAcceptanceTests (Core). Not here: a click in the pinyin line (its API isn't fixed yet; the
// on-screen check covers it) and the caret drawn in the panel.

enum PinyinCaretRime {
    static var dataAvailable: Bool {
        FileManager.default.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent("build/rime_ice.table.bin").path)
    }

    static let typed = "dwzdwda"

    static let left = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")
    static let right = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}")
    static let optionLeft = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}", modifiers: .option)
    static let optionRight = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}", modifiers: .option)
    static let commandLeft = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}", modifiers: .command)
    static let commandRight = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}", modifiers: .command)
    static let home = KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}")
    static let end = KeyEvent(keyCode: VirtualKey.end, characters: "\u{F72B}")

    /// librime's own keys, as the spec names them.
    typealias LibrimeKey = (keycode: Int32, mask: Int32)
    static let altLeft: LibrimeKey = (RimeKey.left, RimeKey.altMask)
    static let altRight: LibrimeKey = (RimeKey.right, RimeKey.altMask)
    /// librime's → with no modifier: a letter (a key) on.
    static let librimeRight: LibrimeKey = (RimeKey.right, 0)
    static let librimeHome: LibrimeKey = (RimeKey.home, 0)
    static let pageDown: LibrimeKey = (RimeKey.pageDown, 0)
    static let librimeSpace: LibrimeKey = (RimeKey.space, 0)

    /// The pinyin line and the candidates: the text, the caret in it, the page and the highlight.
    struct Where: Equatable, CustomStringConvertible {
        var preedit: String
        var cursor: Int
        var page: Int
        var highlighted: Int
        var candidates: [String]

        init(_ snapshot: EngineSnapshot) {
            (preedit, cursor, page, highlighted) = (snapshot.preedit, snapshot.cursor, snapshot.pageNumber, snapshot.highlighted)
            candidates = snapshot.candidates.map(\.text)
        }

        var atTheEnd: Bool { cursor == preedit.count }
        var description: String {
            "\"\(preedit.prefix(cursor))|\(preedit.dropFirst(cursor))\" page \(page) ⟨\(highlighted)⟩ \(candidates)"
        }
    }

    /// librime alone (a session of its own, `session`'s): `typed` typed, then `keys` given as they are. Cleared after:
    /// nothing put in, nothing learned.
    static func librime(_ keys: [LibrimeKey], typed: String = typed,
                        session make: () throws -> RimeSession = { try RimeFixture.session() }) throws -> (where: Where, raw: String, commit: String?) {
        let session = try make()
        defer { session.clearComposition() }
        type(typed, into: session)
        for key in keys { _ = session.processKey(key.keycode, mask: key.mask) }
        return (Where(session.snapshot()), session.rawInput, session.takeCommit())
    }

    /// A composer of its own over librime (the process's, or `engine`), `typed` typed, the candidates in a row or a column.
    final class Typing {
        let composer: Composer
        private(set) var committed: [String] = []

        init(horizontal: Bool, typed: String = PinyinCaretRime.typed, scheme: PinyinScheme = .full,
             engine: RimeSession? = nil) throws {
            composer = Composer(engine: try engine ?? RimeFixture.session(), actionKey: .enter)
            composer.pinyinScheme = scheme
            composer.horizontalCandidates = horizontal
            for character in typed { _ = composer.handleKeyDown(key(character)) }
            try #require(composer.engineState.isComposing && composer.engineState.candidates.count > 2, "\(now)")
        }

        var now: Where { Where(composer.engineState) }
        var raw: String { composer.engine?.rawInput ?? "-" }

        /// Presses `key`, a key of the pinyin line: taken (never the app's), nothing put in, the pinyin still typed.
        func press(_ key: KeyEvent, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
            let response = composer.handleKeyDown(key)
            #expect(response.handled, "\(what): taken, not the app's", sourceLocation: sourceLocation)
            #expect(commits(response.effects).isEmpty && composer.engineState.isComposing,
                    "\(what): nothing put in (\(commits(response.effects)), \(now))", sourceLocation: sourceLocation)
        }

        /// Presses `key` (one that may put text in: Space, a digit, Esc), keeping what went in.
        @discardableResult
        func pick(_ key: KeyEvent) -> Bool {
            let response = composer.handleKeyDown(key)
            committed += commits(response.effects)
            return response.handled
        }
    }
}

extension RimeEngineTests {
    /// In the serialized suite of the process's librime (`RimeEngineTests`), named so for `--filter PinyinCaret`.
    @Suite(.enabled(if: PinyinCaretRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    struct PinyinCaretRimeAcceptanceTests {
        typealias R = PinyinCaretRime

        /// The caret starts at the end of the pinyin, candidate 1 highlighted, the candidates librime's for all of it.
        @Test func theCaretStartsAtTheEnd() throws {
            let typing = try R.Typing(horizontal: true)
            #expect(typing.now.atTheEnd && typing.now.highlighted == 0 && typing.now.page == 0, "\(typing.now)")
            #expect(typing.now == (try R.librime([])).where, "\(typing.now)")
        }

        /// ← ← moves the caret two syllables back (librime's ⌥← twice), the candidates recomputed each time; the pinyin
        /// stays as typed.
        @Test func leftTwiceMovesTwoSyllablesBack() throws {
            let one = try R.librime([R.altLeft]).where, two = try R.librime([R.altLeft, R.altLeft]).where
            let typing = try R.Typing(horizontal: true)
            let start = typing.now
            typing.press(R.left, "←")
            #expect(typing.now == one, "← moves the caret a syllable back: \(typing.now), librime's ⌥←: \(one)")
            #expect(typing.now.cursor < start.cursor && typing.now.highlighted == 0 && typing.now.page == 0, "\(typing.now)")
            #expect(typing.now.candidates != start.candidates, "the candidates recomputed: \(typing.now)")
            typing.press(R.left, "← again")
            #expect(typing.now == two, "← again: \(typing.now), librime's ⌥← ⌥←: \(two)")
            #expect(typing.now.cursor < one.cursor && typing.now.candidates != one.candidates, "\(typing.now)")
            #expect(typing.raw == R.typed)
        }

        /// → with the caret at the end browses the candidates: candidate 2, then 3; the caret stays at the end.
        @Test func rightAtTheEndBrowsesTheCandidates() throws {
            let typing = try R.Typing(horizontal: true)
            let start = typing.now
            for highlighted in [1, 2] {
                typing.press(R.right, "→ at the end")
                #expect(typing.now.highlighted == highlighted && typing.now.page == 0, "→: candidate \(highlighted + 1) (\(typing.now))")
                #expect(typing.now.atTheEnd && typing.now.candidates == start.candidates, "→: the caret stays at the end (\(typing.now))")
            }
            #expect(typing.raw == R.typed)
        }

        /// ← while browsing goes back a candidate; on candidate 1 the next ← moves the caret a syllable back.
        @Test func leftWhileBrowsingGoesBackThenMovesTheCaret() throws {
            let one = try R.librime([R.altLeft]).where
            let typing = try R.Typing(horizontal: true)
            let start = typing.now
            typing.press(R.right, "→")
            typing.press(R.right, "→")
            typing.press(R.left, "← while browsing")
            #expect(typing.now.highlighted == 1 && typing.now.atTheEnd, "← while browsing: candidate 2 (\(typing.now))")
            typing.press(R.left, "← while browsing")
            #expect(typing.now == start, "← while browsing: back to candidate 1, the caret at the end (\(typing.now))")
            typing.press(R.left, "← on candidate 1")
            #expect(typing.now == one, "← on candidate 1: the caret a syllable back (\(typing.now)), librime's ⌥←: \(one)")
        }

        /// Another page is browsing too: ← there goes back to the previous page's last, as before; back on candidate 1 of
        /// the first page, ← moves the caret.
        @Test func leftOnAnotherPageIsStillBrowsing() throws {
            let one = try R.librime([R.altLeft]).where
            let typing = try R.Typing(horizontal: true)
            let start = typing.now, size = start.candidates.count
            typing.press(downKey, "↓")
            #expect(typing.now.page == 1 && typing.now.highlighted == 0 && typing.now.atTheEnd, "↓: the next page (\(typing.now))")
            typing.press(R.left, "← on the next page's first")
            #expect(typing.now.page == 0 && typing.now.highlighted == size - 1 && typing.now.atTheEnd,
                    "← on the next page's first: the previous page's last (\(typing.now))")
            for _ in 0..<(size - 1) { typing.press(R.left, "← while browsing") }
            #expect(typing.now == start, "back on candidate 1 (\(typing.now))")
            typing.press(R.left, "← on candidate 1")
            #expect(typing.now == one, "← on candidate 1: the caret a syllable back (\(typing.now)), librime's ⌥←: \(one)")
        }

        /// ← step by step to the start of the pinyin; there ← does nothing (it doesn't go round to the end), and is still
        /// taken. → from the start moves the caret forward.
        @Test func leftAtTheStartDoesNothing() throws {
            let typing = try R.Typing(horizontal: true)
            var cursors = [typing.now.cursor]
            while typing.now.cursor > 0, cursors.count <= R.typed.count + 1 {
                typing.press(R.left, "← toward the start")
                #expect(typing.now.cursor < cursors[cursors.count - 1] && typing.now.highlighted == 0,
                        "← steps back (\(cursors) then \(typing.now))")
                cursors.append(typing.now.cursor)
                if typing.now.cursor >= cursors[cursors.count - 2] { break }
            }
            try #require(typing.now.cursor == 0, "← reaches the start of the pinyin (\(cursors), \(typing.now))")
            let atStart = typing.now
            for _ in 0..<3 {
                typing.press(R.left, "← at the start")
                #expect(typing.now == atStart, "← at the start: nothing happens (\(typing.now))")
            }
            #expect(typing.raw == R.typed)
            typing.press(R.right, "→ at the start")
            #expect(typing.now.cursor > 0 && !typing.now.atTheEnd && typing.now.highlighted == 0,
                    "→ from the start: the caret forward (\(typing.now))")
        }

        /// → with the caret inside the pinyin moves it forward one letter (librime's →; owner, 2026-12-03): from
        /// "d w z d|wda" to after "w", then into "da" ("d|a"), then to the end, where the candidates are all of it again;
        /// the next → browses.
        @Test func rightInsideThePinyinMovesTheCaretBackToTheEnd() throws {
            let forward = try R.librime([R.altLeft, R.altLeft, R.librimeRight]).where
            let further = try R.librime([R.altLeft, R.altLeft, R.librimeRight, R.librimeRight]).where
            let typing = try R.Typing(horizontal: true)
            let start = typing.now
            typing.press(R.left, "←")
            let one = typing.now
            typing.press(R.left, "← again")
            let two = typing.now
            try #require(two.cursor < one.cursor && one.cursor < start.cursor, "← ← moved the caret (\(one), \(two))")
            typing.press(R.right, "→ inside the pinyin")
            #expect(typing.now.cursor > two.cursor && typing.now.highlighted == 0, "→ inside: the caret forward (\(typing.now))")
            #expect(typing.now == forward, "→ inside: \(typing.now), librime's →: \(forward)")
            typing.press(R.right, "→ inside the pinyin, into da")
            #expect(typing.now == further && !typing.now.atTheEnd, "→ a letter into da: \(typing.now), librime's → →: \(further)")
            typing.press(R.right, "→ inside the pinyin")
            #expect(typing.now == start, "→: the caret back at the end, candidate 1, all of it (\(typing.now))")
            typing.press(R.right, "→ at the end")
            #expect(typing.now.highlighted == 1 && typing.now.atTheEnd, "→ at the end: candidate 2 (\(typing.now))")
        }

        /// ⌥← ⌥→ keep their syllable steps: librime's own.
        @Test func optionArrowsKeepTheirSyllableSteps() throws {
            let steps: [(KeyEvent, R.LibrimeKey, String)] = [
                (R.optionLeft, R.altLeft, "⌥←"), (R.optionLeft, R.altLeft, "⌥← again"), (R.optionRight, R.altRight, "⌥→"),
            ]
            let typing = try R.Typing(horizontal: true)
            var given: [R.LibrimeKey] = []
            for (event, librimeKey, name) in steps {
                given.append(librimeKey)
                let expected = try R.librime(given).where
                typing.press(event, name)
                #expect(typing.now == expected, "\(name): \(typing.now), librime's: \(expected)")
            }
        }

        /// ⌘← and Home go to the start of the pinyin, ⌘→ and End to its end (candidate 1, all of it again).
        @Test func commandArrowsHomeAndEndGoToTheEnds() throws {
            let first = try R.librime([R.librimeHome]).where
            let typing = try R.Typing(horizontal: true)
            let start = typing.now
            typing.press(R.left, "←")
            typing.press(R.left, "←")
            typing.press(R.commandRight, "⌘→")
            #expect(typing.now == start, "⌘→: the end of the pinyin (\(typing.now))")
            typing.press(R.commandLeft, "⌘←")
            #expect(typing.now.cursor == 0 && typing.now == first, "⌘←: the start of the pinyin (\(typing.now)), Home: \(first)")
            typing.press(R.end, "End")
            #expect(typing.now == start, "End: the end of the pinyin (\(typing.now))")
            typing.press(R.home, "Home")
            #expect(typing.now.cursor == 0 && typing.now == first, "Home: the start of the pinyin (\(typing.now))")
            typing.press(R.commandRight, "⌘→")
            #expect(typing.now == start, "⌘→ from the start: the end (\(typing.now))")
            #expect(typing.raw == R.typed)
        }

        /// ↑↓ keep turning the page, the caret where it is: at the end, and moved back.
        @Test func upAndDownStillTurnThePage() throws {
            let nextPage = try R.librime([R.pageDown]).where
            let movedNextPage = try R.librime([R.altLeft, R.altLeft, R.pageDown]).where
            let typing = try R.Typing(horizontal: true)
            let start = typing.now
            typing.press(downKey, "↓")
            #expect(typing.now == nextPage && typing.now.page == 1, "↓: the next page (\(typing.now))")
            typing.press(upKey, "↑")
            #expect(typing.now == start, "↑: the page before (\(typing.now))")
            typing.press(R.left, "←")
            typing.press(R.left, "←")
            let moved = typing.now
            try #require(moved.cursor < start.cursor, "← ← moved the caret (\(moved))")
            typing.press(downKey, "↓ with the caret moved")
            #expect(typing.now == movedNextPage && typing.now.cursor == moved.cursor, "↓: the next page, the caret stays (\(typing.now))")
            typing.press(upKey, "↑ with the caret moved")
            #expect(typing.now == moved, "↑: the page before, the caret stays (\(typing.now))")
        }

        /// Space picks the candidate highlighted, the one the engine shows for the text before the caret; the rest goes
        /// on being typed, and the next Space puts all of it in.
        @Test func spacePicksTheCandidateForTheCaret() throws {
            let moved = try R.librime([R.altLeft, R.altLeft]), picked = try R.librime([R.altLeft, R.altLeft, R.librimeSpace])
            let typing = try R.Typing(horizontal: true)
            typing.press(R.left, "←")
            typing.press(R.left, "←")
            let shown = try #require(typing.now.candidates.first)
            #expect(shown == moved.where.candidates.first, "the candidate for the text before the caret (\(typing.now))")
            #expect(typing.pick(spaceKey), "Space taken")
            #expect(typing.committed == (picked.commit.map { [$0] } ?? []), "Space: \(typing.committed), librime's: \(picked.commit ?? "-")")
            #expect(typing.now == picked.where, "Space: \(typing.now), librime's: \(picked.where)")
            for _ in 0..<5 where typing.composer.engineState.isComposing { typing.pick(spaceKey) }
            let all = typing.committed.joined()
            #expect(all.hasPrefix(shown) && !typing.composer.engineState.isComposing, "put in: \(typing.committed), picked first: \(shown)")
            #expect(all == shown + (picked.where.candidates.first ?? ""), "put in: \(all)")
        }

        /// A digit picks as usual, from the candidates for the text before the caret.
        @Test func digitsPickAsUsual() throws {
            let picked = try R.librime([R.altLeft, R.altLeft, (0x32, 0)])
            let typing = try R.Typing(horizontal: true)
            typing.press(R.left, "←")
            typing.press(R.left, "←")
            #expect(typing.pick(key("2")), "2 taken")
            #expect(typing.committed == (picked.commit.map { [$0] } ?? []) && typing.now == picked.where,
                    "2: \(typing.committed) \(typing.now), librime's: \(picked.commit ?? "-") \(picked.where)")
            typing.pick(escKey)
        }

        /// A letter typed goes in at the caret, ⌫ deletes the letter before it (librime's own).
        @Test func typingInsertsAtTheCaretAndDeleteRemovesBeforeIt() throws {
            let inserted = try R.librime([R.altLeft, (0x78, 0)]), deleted = try R.librime([R.altLeft, (0x78, 0), (RimeKey.backSpace, 0)])
            let typing = try R.Typing(horizontal: true)
            typing.press(R.left, "←")
            typing.press(key("x"), "x")
            #expect(typing.raw == inserted.raw && typing.raw != R.typed + "x" && typing.now == inserted.where,
                    "x at the caret: \(typing.raw) \(typing.now), librime's: \(inserted.raw) \(inserted.where)")
            typing.press(backspaceKey, "⌫")
            #expect(typing.raw == deleted.raw && typing.now == deleted.where,
                    "⌫ before the caret: \(typing.raw) \(typing.now), librime's: \(deleted.raw) \(deleted.where)")
            typing.pick(escKey)
        }

        /// Esc clears, with the caret moved and while browsing: nothing is put in.
        @Test func escClears() throws {
            for (keys, what) in [([R.left, R.left, R.right], "the caret moved"), ([R.right, R.right], "browsing")] {
                let typing = try R.Typing(horizontal: true)
                for key in keys { typing.press(key, what) }
                #expect(typing.pick(escKey), "Esc taken (\(what))")
                #expect(typing.committed.isEmpty && !typing.composer.engineState.isComposing && typing.raw == "",
                        "Esc (\(what)): cleared, nothing put in (\(typing.committed), \(typing.raw))")
            }
        }

        /// In a column ← → keep turning the page (AGENTS.md rule 1), never the caret, ← on the first page doing nothing;
        /// ↑↓ choose; ⌥← still moves the caret a syllable.
        @Test func aColumnKeepsLeftAndRightForThePage() throws {
            let nextPage = try R.librime([R.pageDown]).where, one = try R.librime([R.altLeft]).where
            let typing = try R.Typing(horizontal: false)
            let start = typing.now
            typing.press(R.right, "→ in a column")
            #expect(typing.now == nextPage && typing.now.page == 1, "→ in a column: the next page (\(typing.now))")
            typing.press(R.left, "← in a column")
            #expect(typing.now == start, "← in a column: the page before (\(typing.now))")
            typing.press(R.left, "← in a column, on the first page")
            #expect(typing.now == start, "← on the first page: nothing, the caret stays at the end (\(typing.now))")
            typing.press(downKey, "↓ in a column")
            #expect(typing.now.highlighted == 1 && typing.now.atTheEnd && typing.now.candidates == start.candidates,
                    "↓ in a column: candidate 2 (\(typing.now))")
            typing.press(upKey, "↑ in a column")
            #expect(typing.now == start, "↑ in a column: candidate 1 (\(typing.now))")
            typing.press(R.optionLeft, "⌥← in a column")
            #expect(typing.now == one, "⌥← in a column: \(typing.now), librime's ⌥←: \(one)")
        }

        /// Through a field's session (`FakeHost`), in a row: no key of the pinyin line reaches the app, nothing goes into
        /// the field, and the panel shows the candidates and the highlight the engine has after each key.
        @Test func throughASessionNoKeyReachesTheApp() throws {
            var config = Config.default
            config.uiLanguage = "en"
            config.candidateLayout = .horizontal
            config.inputLanguages = [.chinese, .english]
            config.defaultInput = .chinese
            let fixed = config
            let rime = try RimeFixture.session()
            var services = SessionServices(loadSettings: { fixed })
            services.levelOne = { .engine(rime) }
            let host = FakeHost(services: services)
            host.focus()
            for character in R.typed { host.press(key(character)) }
            try #require(host.composer.engineState.isComposing && host.composer.engineState.cursor == host.composer.engineState.preedit.count)
            func pressed(_ event: KeyEvent, _ name: String) {
                #expect(host.press(event), "\(name): taken, not the app's")
                let state = host.composer.engineState
                #expect(host.document.isEmpty && state.isComposing && host.composer.engine?.rawInput == R.typed,
                        "\(name): nothing put in (\(host.document)), the pinyin as typed")
                #expect(host.panel?.rows.map(\.text) == state.candidates.map(\.text) && host.panel?.highlighted == state.highlighted,
                        "\(name): the panel shows the engine's candidates (\(String(describing: host.panel?.rows.map(\.text))))")
            }
            pressed(R.left, "←")
            #expect(host.composer.engineState.cursor < host.composer.engineState.preedit.count, "←: the caret moved back")
            let keys: [(KeyEvent, String)] = [
                (R.left, "← again"), (R.right, "→"), (R.right, "→ again"), (R.right, "→ at the end"), (R.left, "← while browsing"),
                (R.left, "← on candidate 1"), (R.optionLeft, "⌥←"), (R.optionRight, "⌥→"), (R.commandLeft, "⌘←"),
                (R.commandRight, "⌘→"), (R.home, "Home"), (R.end, "End"), (downKey, "↓"), (upKey, "↑"),
            ]
            for (event, name) in keys { pressed(event, name) }
        }
    }
}

/// Double pinyin (Xiaohe), deployed as the app deploys it (as `CandidateKeysSchemeTests` does), in a process of its own
/// (librime starts once per process): the same caret keys as full pinyin's. `nihcuijp` is ni hao shi jie (你好世界).
enum PinyinCaretShuangpin {
    static let workerKey = "ALLINONEIME_PINYIN_CARET_WORKER"
    static let rootKey = "ALLINONEIME_PINYIN_CARET_ROOT"
    static var worker: Bool { ProcessInfo.processInfo.environment[workerKey] == "xiaohe" }
    static let typed = "nihcuijp"

    /// Runs this test binary again for `PinyinCaretShuangpinWorker` alone, in a folder of its own, and waits for it.
    static func run() throws {
        let root = TestScratch.temporary("pinyin-caret-shuangpin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("worker-output.txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        let filter = "PinyinCaretShuangpinWorker"
        if let index = CommandLine.arguments.firstIndex(of: "--test-bundle-path"), index + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[index + 1]
            process.arguments = ["--test-bundle-path", path, "--filter", filter, path, "--testing-library", "swift-testing"]
        } else {
            process.arguments = ["--testing-library", "swift-testing", "--filter", filter]
        }
        var environment = ProcessInfo.processInfo.environment
        environment[workerKey] = "xiaohe"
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
        try #require(process.terminationReason == .exit && process.terminationStatus == 0, "xiaohe:\n\(report)")
        try #require(report.contains("PINYIN_CARET_WORKER_FINISHED"), "xiaohe didn't run:\n\(report)")
    }

    /// A session of the worker's librime, on Xiaohe.
    static func session() throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema(PinyinScheme.xiaohe.schema), "couldn't select Xiaohe")
        return session
    }

    /// librime alone on Xiaohe, `typed` typed, then `keys`.
    static func librime(_ keys: [PinyinCaretRime.LibrimeKey]) throws -> PinyinCaretRime.Where {
        try PinyinCaretRime.librime(keys, typed: typed, session: { try session() }).where
    }

    /// The worker's part: librime deployed with Xiaohe in `root`, then ← ← (a syllable each) and → (a key each, owner
    /// 2026-12-03) on `typed`, each step against librime's own.
    static func scenario(_ root: URL) throws {
        let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua",
                                                             script: String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8))
        let user = root.appendingPathComponent("Rime")
        _ = try FuzzyPinyin.apply([], characters: .simplified, scheme: .xiaohe,
                                  schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
        #expect(try PinyinScheme.applySchemaList(.xiaohe, userDir: user) == .written)
        try RimeService.shared.start(sharedDataDir: pack, userDataDir: user, logDir: nil, fullCheck: true,
                                     openCCDir: TraditionalChineseRimeTests.openCC)
        try #require(RimeService.shared.waitUntilReady(timeout: 180))
        typealias R = PinyinCaretRime
        let one = try librime([R.altLeft]), two = try librime([R.altLeft, R.altLeft])
        let forward = try librime([R.altLeft, R.altLeft, R.librimeRight])
        let typing = try R.Typing(horizontal: true, typed: typed, scheme: .xiaohe, engine: session())
        let start = typing.now
        #expect(start.atTheEnd && start.highlighted == 0, "Xiaohe: the caret starts at the end (\(start))")
        typing.press(R.left, "Xiaohe ←")
        #expect(typing.now == one && one.cursor < start.cursor && one.candidates != start.candidates,
                "Xiaohe ←: \(typing.now), librime's ⌥←: \(one)")
        typing.press(R.left, "Xiaohe ← again")
        #expect(typing.now == two && two.cursor < one.cursor, "Xiaohe ← again: \(typing.now), librime's ⌥← ⌥←: \(two)")
        typing.press(R.right, "Xiaohe → inside the pinyin")
        #expect(typing.now == forward && forward.cursor > two.cursor, "Xiaohe → inside: \(typing.now), librime's →: \(forward)")
        for _ in 0..<4 where !typing.now.atTheEnd { typing.press(R.right, "Xiaohe → inside the pinyin") }
        #expect(typing.now == start, "Xiaohe →: back at the end, candidate 1 (\(typing.now))")
        typing.press(R.right, "Xiaohe → at the end")
        #expect(typing.now.highlighted == 1 && typing.now.atTheEnd, "Xiaohe → at the end: candidate 2 (\(typing.now))")
    }
}

@Suite(.serialized, .enabled(if: PinyinCaretShuangpin.worker))
struct PinyinCaretShuangpinWorker {
    @Test func runScenario() throws {
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[PinyinCaretShuangpin.rootKey]))
        try PinyinCaretShuangpin.scenario(root)
        print("PINYIN_CARET_WORKER_FINISHED")
    }
}

/// Double pinyin moves its caret as full pinyin does (PINYIN-CARET-SPEC.md: full pinyin and double pinyin).
struct PinyinCaretShuangpinRimeAcceptanceTests {
    @Test(.enabled(if: !PinyinCaretShuangpin.worker && ShuangpinSchemaTests.runs, "needs rime-ice and OpenCC's data (make deps)"))
    func doublePinyinMovesTheCaretTheSameWay() throws { try PinyinCaretShuangpin.run() }
}
