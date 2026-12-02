import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

// Wubi 86 moves its caret as pinyin does (0.7.7; the owner, 2026-12-02: "Wubi 86 should behave like the Mac's native
// typing"; by AGENTS.md rule 1 the same arrow, caret and click behaviour as full pinyin's, PR #242), with the real librime
// on rime-wubi's wubi86 schema set up as the app sets it up (`make deps`' rime-wubi linked into the pack, the patch and
// schema list the settings write). Written from the spec by a separate agent; the implementer doesn't edit it (AGENTS.md
// rule 11).
//
// A Wubi code is letters only: each letter is one caret step. In a row (the default layout), the highlight on the first
// candidate of the first page: ← moves the caret one letter back (nothing at the start, the key still taken), → one letter
// on while it is inside the code; the candidates are those of the letters before the caret (as librime shows them for
// those letters typed alone). → with the caret at the end, and ← → while the candidates are browsed, move the highlight,
// across pages; the caret isn't drawn while browsing (`Composer.hidesPinyinCaret`). ⌘← ⌘→ go to the code's start and
// end; a click on the panel's line (`Composer.placeCaret(atIndex:)`, `SessionEvent.placeCaret`) puts the caret between
// letters. In a column ← → turn the page, ↑↓ move. Unchanged: Space, digits, Return, ⌫, Esc, a code of four letters
// waiting for a pick, a fifth letter typed on, "z" then pinyin looked up. Each step is checked against librime itself (a
// session of its own given librime's own keys: its ← → move a letter on wubi86, Home End to either end).
//
// Codes (rime-wubi's wubi86.dict.yaml at the commit the Makefile pins, and what librime showed for them on this Mac):
// wqvb 你好 您好 (wqv 你好 您好 父女…, wq 你 低 像…, w 人 他 个…); gg 五 一 王 … (more than a page; g 一 不 到…); ggll 一
// alone; trntg (a fifth letter) composed on; zwo 我 (its code trnt beside it). Each scenario in a process of its own (librime
// starts once per process), in temporary folders, never the user's Rime data. Wubi at level two, in one @'s text, Hindi
// and voice: WubiCaretAcceptanceTests (Core).

enum WubiCaretRime {
    static let workerKey = "ALLINONEIME_WUBI_CARET_WORKER"
    static let rootKey = "ALLINONEIME_WUBI_CARET_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }
    /// Where `make deps` puts the Wubi data the app carries (Contents/SharedSupport/rime-wubi).
    static let wubiData = RimeFixture.thirdParty.appendingPathComponent("rime-wubi")
    static let openCC = RimeFixture.thirdParty.appendingPathComponent("opencc", isDirectory: true)

    static var dataAvailable: Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent("build/rime_ice.table.bin").path)
            && PinyinScheme.wubiData.allSatisfy { fm.fileExists(atPath: wubiData.appendingPathComponent($0).path) }
            && fm.fileExists(atPath: openCC.path)
    }

    static var runs: Bool { worker == nil && (dataAvailable || RimeFixture.dataRequired) }

    static let code = "wqvb"

    static let left = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")
    static let right = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}")
    static let commandLeft = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}", modifiers: .command)
    static let commandRight = KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}", modifiers: .command)
    static let home = KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}")
    static let end = KeyEvent(keyCode: VirtualKey.end, characters: "\u{F72B}")

    /// librime's own keys.
    typealias LibrimeKey = (keycode: Int32, mask: Int32)
    static let librimeLeft: LibrimeKey = (RimeKey.left, 0)
    static let librimeRight: LibrimeKey = (RimeKey.right, 0)
    static let librimeHome: LibrimeKey = (RimeKey.home, 0)
    static let pageDown: LibrimeKey = (RimeKey.pageDown, 0)
    static let librimeSpace: LibrimeKey = (RimeKey.space, 0)

    /// Runs `scenario` in a copy of this test process with a folder of its own, and waits for it.
    static func run(_ scenario: String) throws {
        let root = TestScratch.temporary("wubi-caret-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("worker-output.txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        let filter = "WubiCaretRimeWorker"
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
        try #require(report.contains("WUBI_CARET_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(report)")
    }

    /// librime started in `root` as the app starts it with Wubi picked: the Chinese pack (rime-ice's data) with the app's
    /// Wubi data linked into it (`LanguagePackStore.linkData`), Wubi's patch and the schema list written, a full check.
    static func start(_ root: URL) throws {
        let fm = FileManager.default
        let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua",
                                                             script: String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8))
        for name in PinyinScheme.wubiData { try? fm.removeItem(at: pack.appendingPathComponent(name)) }
        let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks"))
        try store.linkData(.chinesePinyin, from: wubiData, names: PinyinScheme.wubiData)
        let user = root.appendingPathComponent("Rime")
        _ = try FuzzyPinyin.apply([], characters: .simplified, scheme: .wubi,
                                  schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
        _ = try PinyinScheme.applySchemaList(.wubi, userDir: user)
        try RimeService.shared.start(sharedDataDir: pack, userDataDir: user, logDir: nil, fullCheck: true, openCCDir: openCC)
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
    }

    /// A session of the worker's librime, on wubi86.
    static func session() throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema("wubi86"), "couldn't select wubi86")
        return session
    }

    /// The code's line and the candidates: the text, the caret in it, the page and the highlight.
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

    /// librime alone (a session of its own): `typed` typed, then `keys` given as they are. Cleared after.
    static func librime(_ keys: [LibrimeKey], typed: String = code) throws -> (where: Where, raw: String, commit: String?) {
        let session = try session()
        defer { session.clearComposition() }
        for byte in typed.utf8 { _ = session.processKey(Int32(byte), mask: 0) }
        var commit: String?
        for key in keys {
            _ = session.processKey(key.keycode, mask: key.mask)
            if let text = session.takeCommit() { commit = (commit ?? "") + text }
        }
        return (Where(session.snapshot()), session.rawInput, commit)
    }

    /// The candidates librime shows for `letters` typed alone (the first page).
    static func alone(_ letters: String) throws -> [String] { try librime([], typed: letters).where.candidates }

    /// A composer of its own over a wubi86 session, typing Wubi (`pinyinScheme` `.wubi`), `typed` typed, the candidates in
    /// a row or a column.
    final class Typing {
        let composer: Composer
        private(set) var committed: [String] = []

        init(horizontal: Bool = true, typed: String = WubiCaretRime.code) throws {
            composer = Composer(engine: try WubiCaretRime.session(), actionKey: .enter)
            composer.pinyinScheme = .wubi
            composer.horizontalCandidates = horizontal
            for character in typed { _ = composer.handleKeyDown(key(character)) }
            try #require(composer.engineState.isComposing && composer.engineState.candidates.count >= 2, "\(now)")
        }

        var now: Where { Where(composer.engineState) }
        var raw: String { composer.engine?.rawInput ?? "-" }

        /// Presses `key`, a key of the code's line: taken (never the app's), nothing put in, the code still typed.
        func press(_ key: KeyEvent, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
            let response = composer.handleKeyDown(key)
            #expect(response.handled, "\(what): taken, not the app's", sourceLocation: sourceLocation)
            #expect(commits(response.effects).isEmpty && composer.engineState.isComposing,
                    "\(what): nothing put in (\(commits(response.effects)), \(now))", sourceLocation: sourceLocation)
        }

        /// Presses `key` (one that may put text in: Space, a digit, Return, Esc), keeping what went in.
        @discardableResult
        func pick(_ key: KeyEvent) -> Bool {
            let response = composer.handleKeyDown(key)
            committed += commits(response.effects)
            return response.handled
        }
    }

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "letters": { root in try start(root); try letters() },
        "browse": { root in try start(root); try browse() },
        "pages": { root in try start(root); try pages() },
        "edges": { root in try start(root); try edges() },
        "click": { root in try start(root); try click() },
        "picks": { root in try start(root); try picks() },
        "column": { root in try start(root); try column() },
        "unchanged": { root in try start(root); try unchanged() },
        "lookup": { root in try start(root); try lookup() },
        "session": { root in try start(root); try throughASession() },
    ]
}

// MARK: - The scenarios

extension WubiCaretRime {
    /// ← step by step: one letter back each time (librime's ←), the candidates those of the letters before the caret; at
    /// the start ← does nothing (taken); → step by step back to the end, one letter each; there → browses.
    static func letters() throws {
        let typing = try Typing()
        let start = typing.now
        #expect(start.atTheEnd && start.highlighted == 0 && start.page == 0, "the caret starts at the end (\(start))")
        #expect(start == (try librime([])).where, "\(start)")
        var given: [LibrimeKey] = []
        for back in 1...code.count {
            typing.press(left, "← \(back)")
            given.append(librimeLeft)
            let expected = try librime(given).where
            #expect(typing.now.cursor == code.count - back, "← moves the caret one letter back: \(typing.now)")
            #expect(typing.now == expected, "← \(back): \(typing.now), librime's ←: \(expected)")
            #expect(typing.now.highlighted == 0 && typing.now.page == 0 && !typing.composer.hidesPinyinCaret, "\(typing.now)")
            if back < code.count {
                let before = String(code.prefix(code.count - back))
                #expect(typing.now.candidates == (try alone(before)), "the candidates of \(before): \(typing.now)")
            }
        }
        let atStart = typing.now
        for _ in 0..<3 {
            typing.press(left, "← at the start")
            #expect(typing.now == atStart, "← at the start: nothing happens (\(typing.now))")
        }
        #expect(typing.raw == code, "the code as typed (\(typing.raw))")
        for on in 1...code.count {
            typing.press(right, "→ \(on) inside the code")
            #expect(typing.now.cursor == on && typing.now.highlighted == 0, "→ moves the caret one letter on: \(typing.now)")
            if on < code.count {
                let before = String(code.prefix(on))
                #expect(typing.now.candidates == (try alone(before)), "the candidates of \(before): \(typing.now)")
            }
        }
        #expect(typing.now == start, "→ back at the end: the whole code's candidates (\(typing.now))")
        typing.press(right, "→ at the end")
        #expect(typing.now.highlighted == 1 && typing.now.atTheEnd && typing.now.candidates == start.candidates,
                "→ at the end: candidate 2, the caret stays (\(typing.now))")
    }

    /// → at the end: candidate 2, the caret not drawn; ← back to candidate 1, drawn again; the next ← moves the caret.
    static func browse() throws {
        let one = try librime([librimeLeft]).where
        let typing = try Typing()
        let start = typing.now
        typing.press(right, "→ at the end")
        #expect(typing.now.highlighted == 1 && typing.now.atTheEnd && typing.now.candidates == start.candidates, "→: candidate 2 (\(typing.now))")
        #expect(typing.composer.hidesPinyinCaret, "browsing: the caret isn't drawn")
        #expect(SessionText.panelInput(typing.composer)?.caret == nil, "browsing: the panel's line without a caret")
        typing.press(left, "← while browsing")
        #expect(typing.now == start && !typing.composer.hidesPinyinCaret, "← while browsing: candidate 1, the caret drawn (\(typing.now))")
        typing.press(left, "← on candidate 1")
        #expect(typing.now == one && one.cursor == code.count - 1, "← on candidate 1: one letter back (\(typing.now)), librime's ←: \(one)")
    }

    /// A code with more than a page (gg): → goes on across the page, ← back to the previous page's last; ↓ (the next page
    /// in a row) is browsing too; back on candidate 1 of the first page, ← moves the caret.
    static func pages() throws {
        let one = try librime([librimeLeft], typed: "gg").where
        let typing = try Typing(typed: "gg")
        let start = typing.now, size = start.candidates.count
        for _ in 0..<size { typing.press(right, "→ at the end") }
        #expect(typing.now.page == 1 && typing.now.highlighted == 0 && typing.now.atTheEnd,
                "→ past the page's last: the next page's first (\(typing.now))")
        #expect(typing.composer.hidesPinyinCaret, "another page: the caret isn't drawn")
        typing.press(left, "← on the next page's first")
        #expect(typing.now.page == 0 && typing.now.highlighted == size - 1 && typing.now.atTheEnd,
                "← on the next page's first: the previous page's last (\(typing.now))")
        for _ in 0..<(size - 1) { typing.press(left, "← while browsing") }
        #expect(typing.now == start, "back on candidate 1 (\(typing.now))")
        typing.press(downKey, "↓")
        #expect(typing.now.page == 1 && typing.now.atTheEnd && typing.composer.hidesPinyinCaret, "↓: the next page (\(typing.now))")
        typing.press(left, "← on the page turned")
        #expect(typing.now.page == 0 && typing.now.highlighted == size - 1, "← there: the previous page's last (\(typing.now))")
        for _ in 0..<(size - 1) { typing.press(left, "← while browsing") }
        typing.press(left, "← on candidate 1")
        #expect(typing.now == one && one.cursor == 1, "← on candidate 1: one letter back (\(typing.now)), librime's ←: \(one)")
        #expect(typing.now.candidates == (try alone("g")), "the candidates of g: \(typing.now)")
    }

    /// ⌘← goes to the start (librime's Home), ⌘→ to the end, from anywhere, browsing too; Home and End the same.
    static func edges() throws {
        let first = try librime([librimeHome]).where
        let typing = try Typing()
        let start = typing.now
        typing.press(commandLeft, "⌘←")
        #expect(typing.now.cursor == 0 && typing.now == first, "⌘←: the start of the code (\(typing.now)), Home: \(first)")
        typing.press(commandRight, "⌘→")
        #expect(typing.now == start, "⌘→: the end of the code (\(typing.now))")
        typing.press(left, "←")
        typing.press(left, "←")
        typing.press(commandRight, "⌘→ from inside")
        #expect(typing.now == start, "⌘→ from inside: the end (\(typing.now))")
        typing.press(right, "→ at the end")
        typing.press(commandLeft, "⌘← while browsing")
        #expect(typing.now == first && !typing.composer.hidesPinyinCaret, "⌘← while browsing: the start, candidate 1 (\(typing.now))")
        typing.press(end, "End")
        #expect(typing.now == start, "End: the end (\(typing.now))")
        typing.press(home, "Home")
        #expect(typing.now == first, "Home: the start (\(typing.now))")
        #expect(typing.raw == code)
    }

    /// A click on the panel's line at each place in the code: the caret after the letters before it (librime's ← that
    /// many from the end), the candidates theirs, the first highlighted; past the code its end; while browsing too.
    static func click() throws {
        let typing = try Typing()
        let text = typing.composer.markedText, preedit = typing.now.preedit
        try #require(text.hasSuffix(preedit), "the panel's line ends with the code (\(text))")
        let offset = text.count - preedit.count
        for letters in [2, 1, 3, 0, 4] {
            let expected = try librime(Array(repeating: librimeLeft, count: code.count - letters)).where
            _ = typing.composer.placeCaret(atIndex: offset + letters)
            #expect(typing.now.cursor == letters && typing.now == expected, "a click after \(letters) letters: \(typing.now), librime's: \(expected)")
            if letters > 0, letters < code.count {
                #expect(typing.now.candidates == (try alone(String(code.prefix(letters)))), "the candidates of its letters: \(typing.now)")
            }
        }
        _ = typing.composer.placeCaret(atIndex: offset + 1)
        _ = typing.composer.placeCaret(atIndex: offset + 99)
        #expect(typing.now == (try librime([])).where, "a click past the code: its end (\(typing.now))")
        typing.press(right, "→ at the end")
        #expect(typing.now.highlighted == 1)
        let effects = typing.composer.placeCaret(atIndex: offset + 2)
        #expect(typing.now.cursor == 2 && typing.now.highlighted == 0 && !typing.composer.hidesPinyinCaret,
                "a click while browsing: the caret placed, candidate 1 (\(typing.now))")
        #expect(effects.contains(.updateMarkedText) && commits(effects).isEmpty && typing.raw == code, "\(effects)")
    }

    /// Space and a digit pick from the candidates of the letters before the caret (librime's own), the rest going on
    /// being typed; a letter typed goes in at the caret, ⌫ takes the letter before it.
    static func picks() throws {
        let picked = try librime([librimeLeft, librimeLeft, librimeSpace])
        let typing = try Typing()
        typing.press(left, "←")
        typing.press(left, "←")
        let shown = try #require(typing.now.candidates.first)
        #expect(shown == (try alone("wq")).first, "the candidate of wq (\(typing.now))")
        #expect(typing.pick(spaceKey), "Space taken")
        #expect(typing.committed == (picked.commit.map { [$0] } ?? []) && typing.now == picked.where,
                "Space: \(typing.committed) \(typing.now), librime's: \(picked.commit ?? "-") \(picked.where)")
        for _ in 0..<4 where typing.composer.engineState.isComposing { typing.pick(spaceKey) }
        #expect(typing.committed.joined() == shown + (picked.where.candidates.first ?? "") && !typing.composer.engineState.isComposing,
                "put in: \(typing.committed)")

        let digit = try librime([librimeLeft, librimeLeft, (0x32, 0)])
        let two = try Typing()
        two.press(left, "←")
        two.press(left, "←")
        #expect(two.pick(key("2")), "2 taken")
        #expect(two.committed == (digit.commit.map { [$0] } ?? []) && two.now == digit.where,
                "2: \(two.committed) \(two.now), librime's: \(digit.commit ?? "-") \(digit.where)")
        two.pick(escKey)

        let inserted = try librime([librimeLeft, (0x78, 0)]), deleted = try librime([librimeLeft, (0x78, 0), (RimeKey.backSpace, 0)])
        let edit = try Typing()
        edit.press(left, "←")
        edit.press(key("x"), "x")
        #expect(edit.raw == inserted.raw && edit.now == inserted.where, "x at the caret: \(edit.raw) \(edit.now), librime's: \(inserted.raw) \(inserted.where)")
        edit.press(backspaceKey, "⌫")
        #expect(edit.raw == deleted.raw && edit.now == deleted.where, "⌫ before the caret: \(edit.raw) \(edit.now), librime's: \(deleted.raw) \(deleted.where)")
        edit.pick(escKey)
    }

    /// In a column ← → turn the page (librime's Page Down and Up), ← on the first page does nothing, ↑↓ move; the caret
    /// stays at the end.
    static func column() throws {
        let nextPage = try librime([pageDown], typed: "gg").where
        let typing = try Typing(horizontal: false, typed: "gg")
        let start = typing.now
        typing.press(right, "→ in a column")
        #expect(typing.now == nextPage && typing.now.page == 1, "→ in a column: the next page (\(typing.now))")
        typing.press(left, "← in a column")
        #expect(typing.now == start, "← in a column: the page before (\(typing.now))")
        typing.press(left, "← in a column, on the first page")
        #expect(typing.now == start, "← on the first page: nothing, the caret stays at the end (\(typing.now))")
        typing.press(downKey, "↓ in a column")
        #expect(typing.now.highlighted == 1 && typing.now.atTheEnd && typing.now.candidates == start.candidates, "↓: candidate 2 (\(typing.now))")
        typing.press(upKey, "↑ in a column")
        #expect(typing.now == start, "↑: candidate 1 (\(typing.now))")
    }

    /// As before: Space, a digit and Return at the end; ⌫ and Esc; a code of four letters with one candidate waits for a
    /// pick; a fifth letter is typed on (librime's own), nothing put in by itself.
    static func unchanged() throws {
        let picks: [(KeyEvent, [LibrimeKey], String)] = [
            (spaceKey, [librimeSpace], "Space"), (key("2"), [(0x32, 0)], "2"), (enter, [(RimeKey.returnKey, 0)], "Return"),
        ]
        for (event, keys, what) in picks {
            let expected = try librime(keys)
            let typing = try Typing()
            #expect(typing.pick(event), "\(what) taken")
            #expect(typing.committed == (expected.commit.map { [$0] } ?? []) && !typing.composer.engineState.isComposing,
                    "\(what): \(typing.committed), librime's: \(expected.commit ?? "-")")
        }
        let backspaced = try librime([(RimeKey.backSpace, 0)])
        let typing = try Typing()
        typing.press(backspaceKey, "⌫")
        #expect(typing.now == backspaced.where && typing.raw == "wqv", "⌫: \(typing.now), librime's: \(backspaced.where)")
        #expect(typing.pick(escKey) && typing.committed.isEmpty && !typing.composer.engineState.isComposing && typing.raw.isEmpty, "Esc clears")
        for typed in ["ggll", "trntg"] {
            let composer = Composer(engine: try session(), actionKey: .enter)
            composer.pinyinScheme = .wubi
            var put: [String] = []
            for character in typed { put += commits(composer.handleKeyDown(key(character)).effects) }
            let expected = try librime([], typed: typed)
            #expect(put.isEmpty && composer.engineState.isComposing && Where(composer.engineState) == expected.where,
                    "\(typed): nothing goes in by itself (\(put)), \(Where(composer.engineState)), librime's: \(expected.where)")
            composer.engine?.clearComposition()
        }
    }

    /// "z" then pinyin: looked up as before (我 with its code trnt), → at the end browses, ← back; Space puts it in.
    static func lookup() throws {
        let typing = try Typing(typed: "zwo")
        let candidates = typing.composer.engineState.candidates
        #expect(candidates.first?.text == "我" && candidates.first?.comment.contains("trnt") == true, "zwo: \(candidates.prefix(3))")
        typing.press(right, "→ at the end of the lookup")
        #expect(typing.now.highlighted == 1, "→ at the end: candidate 2 (\(typing.now))")
        typing.press(left, "← while browsing")
        #expect(typing.now.highlighted == 0, "← while browsing: candidate 1 (\(typing.now))")
        #expect(typing.pick(spaceKey) && typing.committed == ["我"], "Space: \(typing.committed)")
    }

    /// Through a field's session (`FakeHost`) with Wubi picked, in a row: the panel shows the caret where it is, none while
    /// browsing; a click on its line places it; no key of the code's line reaches the app, nothing goes into the field.
    static func throughASession() throws {
        var config = Config.default
        config.uiLanguage = "en"
        config.candidateLayout = .horizontal
        config.inputLanguages = [.chinese, .english]
        config.defaultInput = .chinese
        config.pinyinScheme = "wubi86"
        let fixed = config
        let rime = try session()
        let wqv = try alone("wqv"), wq = try alone("wq")
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(rime) }
        let host = FakeHost(services: services)
        host.focus()
        for character in code { host.press(key(character)) }
        try #require(host.composer.pinyinScheme == .wubi && host.composer.engineState.isComposing, "Wubi typed (\(host.composer.engineState))")
        func input() -> String { String(describing: host.panel?.input) }
        #expect(host.panel?.input?.caret == 4 && host.panel?.input?.text == code, "\(input())")
        #expect(host.press(left), "←: taken")
        #expect(host.panel?.input?.caret == 3 && host.panel?.rows.map(\.text) == wqv, "←: \(input())")
        #expect(host.press(right) && host.press(right), "→ →: taken")
        #expect(host.panel?.highlighted == 1 && host.panel?.input?.caret == nil, "browsing: no caret drawn (\(input()))")
        #expect(host.press(left), "← while browsing: taken")
        #expect(host.panel?.highlighted == 0 && host.panel?.input?.caret == 4, "candidate 1: the caret drawn again (\(input()))")
        host.send(.placeCaret(2))
        #expect(host.panel?.input?.caret == 2 && host.panel?.rows.map(\.text) == wq, "a click: \(input())")
        let keys: [(KeyEvent, String)] = [
            (left, "←"), (left, "← at the start"), (left, "← again"), (right, "→"), (commandRight, "⌘→"), (right, "→ at the end"),
            (left, "← while browsing"), (commandLeft, "⌘←"), (end, "End"), (home, "Home"), (downKey, "↓"), (upKey, "↑"),
        ]
        for (event, name) in keys {
            #expect(host.press(event), "\(name): taken, not the app's")
            #expect(host.document.isEmpty && host.composer.engineState.isComposing && host.composer.engine?.rawInput == code,
                    "\(name): nothing put in (\(host.document)), the code as typed")
            #expect(host.panel?.rows.map(\.text) == host.composer.engineState.candidates.map(\.text),
                    "\(name): the panel shows the engine's candidates")
        }
    }
}

@Suite(.serialized, .enabled(if: WubiCaretRime.worker != nil))
struct WubiCaretRimeWorker {
    @Test func runScenario() throws {
        let scenario = try #require(WubiCaretRime.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[WubiCaretRime.rootKey]))
        let run = try #require(WubiCaretRime.scenarios[scenario], "unknown scenario \(scenario)")
        try run(root)
        print("WUBI_CARET_WORKER_FINISHED:\(scenario)")
    }
}

@Suite(.serialized, .enabled(if: WubiCaretRime.runs, "needs rime-ice, the Wubi data and OpenCC's data (make deps)"))
struct WubiCaretRimeAcceptanceTests {
    @Test func leftAndRightMoveTheCaretOneLetter() throws { try WubiCaretRime.run("letters") }
    @Test func rightAtTheEndBrowsesThenLeftComesBack() throws { try WubiCaretRime.run("browse") }
    @Test func browsingGoesAcrossPages() throws { try WubiCaretRime.run("pages") }
    @Test func commandArrowsGoToTheStartAndTheEnd() throws { try WubiCaretRime.run("edges") }
    @Test func aClickPutsTheCaretBetweenLetters() throws { try WubiCaretRime.run("click") }
    @Test func spaceDigitsAndLettersWorkAtTheCaret() throws { try WubiCaretRime.run("picks") }
    @Test func aColumnKeepsItsKeys() throws { try WubiCaretRime.run("column") }
    @Test func whatWasThereStaysAsItWas() throws { try WubiCaretRime.run("unchanged") }
    @Test func zLookupStaysAsItWas() throws { try WubiCaretRime.run("lookup") }
    @Test func throughASession() throws { try WubiCaretRime.run("session") }
}
