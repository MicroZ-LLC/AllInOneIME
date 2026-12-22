import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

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

    typealias LibrimeKey = (keycode: Int32, mask: Int32)
    static let altLeft: LibrimeKey = (RimeKey.left, RimeKey.altMask)
    static let altRight: LibrimeKey = (RimeKey.right, RimeKey.altMask)
    static let librimeRight: LibrimeKey = (RimeKey.right, 0)
    static let librimeHome: LibrimeKey = (RimeKey.home, 0)
    static let pageDown: LibrimeKey = (RimeKey.pageDown, 0)
    static let librimeSpace: LibrimeKey = (RimeKey.space, 0)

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

    static func librime(_ keys: [LibrimeKey], typed: String = typed,
                        session make: () throws -> RimeSession = { try RimeFixture.session() }) throws -> (where: Where, raw: String, commit: String?) {
        let session = try make()
        defer { session.clearComposition() }
        type(typed, into: session)
        for key in keys { _ = session.processKey(key.keycode, mask: key.mask) }
        return (Where(session.snapshot()), session.rawInput, session.takeCommit())
    }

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

        func press(_ key: KeyEvent, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
            let response = composer.handleKeyDown(key)
            #expect(response.handled, "\(what): taken, not the app's", sourceLocation: sourceLocation)
            #expect(commits(response.effects).isEmpty && composer.engineState.isComposing,
                    "\(what): nothing put in (\(commits(response.effects)), \(now))", sourceLocation: sourceLocation)
        }

        @discardableResult
        func pick(_ key: KeyEvent) -> Bool {
            let response = composer.handleKeyDown(key)
            committed += commits(response.effects)
            return response.handled
        }
    }
}

extension RimeEngineTests {
    @Suite(.enabled(if: PinyinCaretRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    struct PinyinCaretRimeAcceptanceTests {
        typealias R = PinyinCaretRime

        @Test func theCaretStartsAtTheEnd() throws {
            let typing = try R.Typing(horizontal: true)
            #expect(typing.now.atTheEnd && typing.now.highlighted == 0 && typing.now.page == 0, "\(typing.now)")
            #expect(typing.now == (try R.librime([])).where, "\(typing.now)")
        }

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

        @Test func leftOnAnotherPageIsStillBrowsing() throws {
            let one = try R.librime([R.altLeft]).where
            let typing = try R.Typing(horizontal: true)
            let start = typing.now, size = start.candidates.count
            typing.press(downKey, "↓")
            #expect(typing.now.page == 1 && typing.now.highlighted == 0 && typing.now.atTheEnd, "↓: the next page (\(typing.now))")
            #expect(typing.composer.candidatesExpanded, "↓: the rows open")
            typing.press(R.left, "← on the next page's first")
            #expect(typing.now.page == 0 && typing.now.highlighted == size - 1 && typing.now.atTheEnd,
                    "← on the next page's first: the previous page's last (\(typing.now))")
            for _ in 0..<(size - 1) { typing.press(R.left, "← while browsing") }
            #expect(typing.now == start, "back on candidate 1 (\(typing.now))")
            typing.press(R.left, "← on the first cell of the open rows")
            #expect(typing.now == start && typing.composer.candidatesExpanded,
                    "← on the first cell of the open rows changes nothing (\(typing.now))")
            typing.press(escKey, "Esc: one row")
            #expect(typing.now == start && !typing.composer.candidatesExpanded, "Esc: one row, still on candidate 1 (\(typing.now))")
            typing.press(R.left, "← on candidate 1")
            #expect(typing.now == one, "← on candidate 1: the caret a syllable back (\(typing.now)), librime's ⌥←: \(one)")
        }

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

        @Test func upAndDownStillTurnThePage() throws {
            let nextPage = try R.librime([R.pageDown]).where
            let movedNextPage = try R.librime([R.altLeft, R.altLeft, R.pageDown]).where
            let typing = try R.Typing(horizontal: true)
            let start = typing.now
            typing.press(downKey, "↓")
            #expect(typing.now == nextPage && typing.now.page == 1, "↓: the next page (\(typing.now))")
            typing.press(upKey, "↑")
            #expect(typing.now == start, "↑: the page before (\(typing.now))")
            typing.press(R.left, "← on the first cell of the open rows")
            #expect(typing.now == start && typing.composer.candidatesExpanded,
                    "← on the first cell of the open rows changes nothing (\(typing.now))")
            typing.press(escKey, "Esc: one row")
            #expect(typing.now == start && !typing.composer.candidatesExpanded, "Esc: one row (\(typing.now))")
            typing.press(R.left, "←")
            typing.press(R.left, "←")
            let moved = typing.now
            try #require(moved.cursor < start.cursor, "← ← moved the caret (\(moved))")
            typing.press(downKey, "↓ with the caret moved")
            #expect(typing.now == movedNextPage && typing.now.cursor == moved.cursor, "↓: the next page, the caret stays (\(typing.now))")
            typing.press(upKey, "↑ with the caret moved")
            #expect(typing.now == moved, "↑: the page before, the caret stays (\(typing.now))")
        }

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

        @Test func escClears() throws {
            for (keys, what) in [([R.left, R.left, R.right], "the caret moved"), ([R.right, R.right], "browsing")] {
                let typing = try R.Typing(horizontal: true)
                for key in keys { typing.press(key, what) }
                #expect(typing.pick(escKey), "Esc taken (\(what))")
                #expect(typing.committed.isEmpty && !typing.composer.engineState.isComposing && typing.raw == "",
                        "Esc (\(what)): cleared, nothing put in (\(typing.committed), \(typing.raw))")
            }
        }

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
                let rows = host.composer.candidateRows
                let above = rows?.pages.prefix(rows?.current ?? 0).map(\.candidates.count).reduce(0, +) ?? 0
                let shown = rows?.pages.flatMap(\.candidates).map(\.text) ?? state.candidates.map(\.text)
                #expect(host.panel?.rows.map(\.text) == shown && host.panel?.highlighted == above + state.highlighted,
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
            try #require(host.composer.candidatesExpanded, "↓ ↑: the rows still open")
            func now() -> R.Where { R.Where(host.composer.engineState) }
            let first = now()
            pressed(R.left, "← on the first cell of the open rows")
            #expect(now() == first && host.composer.candidatesExpanded, "← on the first cell changes nothing (\(now()))")
            pressed(escKey, "Esc: one row")
            #expect(now() == first && !host.composer.candidatesExpanded, "Esc: one row (\(now()))")
            pressed(R.left, "← after Esc")
            #expect(now().cursor < first.cursor, "← after Esc: the caret moved back (\(now()))")
        }
    }
}

enum PinyinCaretShuangpin {
    static let workerKey = "ALLINONEIME_PINYIN_CARET_WORKER"
    static let rootKey = "ALLINONEIME_PINYIN_CARET_ROOT"
    static var worker: Bool { ProcessInfo.processInfo.environment[workerKey] == "xiaohe" }
    static let typed = "nihcuijp"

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

    static func session() throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema(PinyinScheme.xiaohe.schema), "couldn't select Xiaohe")
        return session
    }

    static func librime(_ keys: [PinyinCaretRime.LibrimeKey]) throws -> PinyinCaretRime.Where {
        try PinyinCaretRime.librime(keys, typed: typed, session: { try session() }).where
    }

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

struct PinyinCaretShuangpinRimeAcceptanceTests {
    @Test(.enabled(if: !PinyinCaretShuangpin.worker && ShuangpinSchemaTests.runs, "needs rime-ice and OpenCC's data (make deps)"))
    func doublePinyinMovesTheCaretTheSameWay() throws { try PinyinCaretShuangpin.run() }
}
