import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

// 速成 (Quick) moves its caret as Wubi 86 does (issue #234, owner approved 2026-12-04: "Keys and panel exactly as Wubi
// (#242/#245/#250)"; AGENTS.md rule 1), with the real librime on rime-quick's quick5 schema set up as the app sets it up
// (`make deps`' rime-quick data linked into the pack, the patch and schema list the settings write). Written from the spec
// by a separate agent; the implementer doesn't edit it (AGENTS.md rule 11). Mirrors WubiCaretRimeAcceptanceTests.
//
// A Quick code is letters, never syllables: each letter is one caret step. In a row (the default layout), the highlight
// on the first candidate of the first page: ← moves the caret one letter back (nothing at the start, the key still taken),
// → one letter on while it is inside the code; the candidates are those of the letters before the caret (as librime shows
// them for those letters typed alone). → with the caret at the end, and ← → while the candidates are browsed, move the
// highlight, across pages; the caret isn't drawn while browsing (`Composer.hidesPinyinCaret`). ⌘← ⌘→ go to the code's
// start and end; a click on the panel's line (`Composer.placeCaret(atIndex:)`, `SessionEvent.placeCaret`) puts the caret
// between letters. In a column ← → turn the page, ↑↓ move. Space, digits, Return, ⌫, Esc as Wubi's; a code with one
// candidate waits for a pick; a fifth letter is typed on. The panel's line is the Latin letters typed (not Rime's
// radicals). Each step is checked against librime itself (a session of its own given librime's own keys: its ← → move a
// letter on quick5, Home End to either end; seen on this Mac, 2026-12-04).
//
// Unlike Wubi's table, quick5's script translator writes its line in the parts it reads, a space between them, and reads
// them anew as the caret moves: "ofhi" is "of hi" with the caret at the end, "o fh|i" a letter back, "of|hi" two back.
// So where the caret is is counted in letters here (`PinyinCaret.letters`), the delimiters aside.
//
// Codes (librime 1.16.1 on rime-quick @207d1ef with rime-cangjie's cangjie5.base.dict.yaml @fcb3d7d, Hong Kong's
// characters, what picking Quick chooses for one who never chose): ofhi 你的 你得 你我 … (ofh 人少 仯 你 …, of 你 無 係 焦 偽 …,
// o 人); of more than a page; x 的 alone, z 我 alone; ofhia (a fifth letter) composed on. Each scenario in a process of its
// own (librime starts once per process), in temporary folders, never the user's Rime data. Quick at level two, in one @'s
// text, Hindi and voice: QuickCaretAcceptanceTests (Core).
// Assumed (the spec's names): PinyinScheme.quick (schema "quick5"), FuzzyPinyin.apply(..., scheme: .quick, ...),
// PinyinScheme.applySchemaList(.quick, userDir:); Quick's data in ThirdParty/rime-quick or beside rime-ice's in
// ThirdParty/rime-data (the Makefile's), its files those the spec lists.

private enum QuickCaretRime {
    static let workerKey = "ALLINONEIME_QUICK_CARET_WORKER"
    static let rootKey = "ALLINONEIME_QUICK_CARET_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }
    /// rime-quick's files and the Cangjie table its dictionary imports, as the spec lists them (the app carries them in
    /// Contents/SharedSupport/rime-quick and links them into the Chinese pack).
    static let quickFiles = ["quick5.schema.yaml", "quick5.dict.yaml", "quick5.supplement.dict.yaml", "cangjie5.base.dict.yaml"]
    static let openCC = RimeFixture.thirdParty.appendingPathComponent("opencc", isDirectory: true)

    /// Where `make deps` puts Quick's data: a folder of its own, or beside rime-ice's.
    static var quickData: URL? {
        [RimeFixture.thirdParty.appendingPathComponent("rime-quick"), RimeFixture.sharedData].first { folder in
            quickFiles.allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
        }
    }

    static var dataAvailable: Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent("build/rime_ice.table.bin").path)
            && fm.fileExists(atPath: RimeFixture.sharedData.appendingPathComponent("essay.txt").path)
            && quickData != nil && fm.fileExists(atPath: openCC.appendingPathComponent("t2hk.json").path)
    }

    static var runs: Bool { worker == nil && (dataAvailable || RimeFixture.dataRequired) }

    static let code = "ofhi"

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

    /// What librime's line puts between the parts it reads: no letters.
    static let delimiters: Set<Character> = [" ", "'"]

    /// The letters of a line, the delimiters aside.
    static func typedLetters(_ line: String) -> String { line.filter { !delimiters.contains($0) } }

    /// The place in `line` after its `count`th letter (before the delimiter that may follow it): what a click there gives.
    static func index(afterLetters count: Int, in line: String) -> Int {
        guard count > 0 else { return 0 }
        var seen = 0
        for (offset, character) in line.enumerated() where !delimiters.contains(character) {
            seen += 1
            if seen == count { return offset + 1 }
        }
        return line.count
    }

    /// Runs `scenario` in a copy of this test process with a folder of its own, and waits for it.
    static func run(_ scenario: String) throws {
        let root = TestScratch.temporary("quick-caret-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("worker-output.txt")
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(CommandLine.arguments.first))
        let filter = "QuickCaretRimeWorker"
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
        try #require(report.contains("QUICK_CARET_WORKER_FINISHED:\(scenario)"), "\(scenario) didn't run:\n\(report)")
    }

    /// librime started in `root` as the app starts it with Quick picked: the Chinese pack (rime-ice's data) with the app's
    /// Quick data linked into it (`LanguagePackStore.linkData`), Quick's patch (Hong Kong's characters) and the schema
    /// list written, a full check.
    static func start(_ root: URL) throws {
        let fm = FileManager.default
        let quick = try #require(quickData, "Quick's data (make deps)")
        let pack = try RemovedCandidatesFilterRimeTests.pack(root, code: "rime-lua",
                                                             script: String(contentsOf: RemovedCandidatesFilterRimeTests.script, encoding: .utf8))
        for name in quickFiles { try? fm.removeItem(at: pack.appendingPathComponent(name)) }
        let store = LanguagePackStore(directory: root.appendingPathComponent("LanguagePacks"))
        try store.linkData(.chinesePinyin, from: quick, names: quickFiles)
        let user = root.appendingPathComponent("Rime")
        _ = try FuzzyPinyin.apply([], characters: .hongkong, scheme: .quick,
                                  schema: pack.appendingPathComponent("rime_ice.schema.yaml"), userDir: user)
        _ = try PinyinScheme.applySchemaList(.quick, userDir: user)
        try RimeService.shared.start(sharedDataDir: pack, userDataDir: user, logDir: nil, fullCheck: true, openCCDir: openCC)
        try #require(RimeService.shared.waitUntilReady(timeout: 180), "librime didn't deploy")
    }

    /// A session of the worker's librime, on quick5.
    static func session() throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema("quick5"), "couldn't select quick5")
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

        /// How many letters are before the caret.
        var letters: Int { PinyinCaret.letters(before: cursor, in: preedit) }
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

    /// A composer of its own over a quick5 session, typing Quick (`pinyinScheme` `.quick`), `typed` typed, the candidates in
    /// a row or a column.
    final class Typing {
        let composer: Composer
        private(set) var committed: [String] = []

        init(horizontal: Bool = true, typed: String = QuickCaretRime.code) throws {
            composer = Composer(engine: try QuickCaretRime.session(), actionKey: .enter)
            composer.pinyinScheme = .quick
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
        "session": { root in try start(root); try throughASession() },
    ]
}

// MARK: - The scenarios

extension QuickCaretRime {
    /// ← step by step: one letter back each time (librime's ←), the candidates those of the letters before the caret; at
    /// the start ← does nothing (taken); → step by step back to the end, one letter each; there → browses.
    static func letters() throws {
        let typing = try Typing()
        let start = typing.now
        #expect(start.atTheEnd && start.letters == code.count && start.highlighted == 0 && start.page == 0, "the caret starts at the end (\(start))")
        #expect(start == (try librime([])).where, "\(start)")
        let line = SessionText.panelInput(typing.composer)?.text ?? ""
        #expect(typedLetters(line) == code && !line.containsHan, "the panel's line is the letters typed: \"\(line)\"")
        var given: [LibrimeKey] = []
        for back in 1...code.count {
            typing.press(left, "← \(back)")
            given.append(librimeLeft)
            let expected = try librime(given).where
            #expect(typing.now.letters == code.count - back, "← moves the caret one letter back: \(typing.now)")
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
            #expect(typing.now.letters == on && typing.now.highlighted == 0, "→ moves the caret one letter on: \(typing.now)")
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
        #expect(typing.now == one && one.letters == code.count - 1, "← on candidate 1: one letter back (\(typing.now)), librime's ←: \(one)")
    }

    /// A code with more than a page (of): → goes on across the page, ← back to the previous page's last; ↓ (the next page
    /// in a row) is browsing too; back on candidate 1 of the first page, ← moves the caret.
    static func pages() throws {
        let one = try librime([librimeLeft], typed: "of").where
        let typing = try Typing(typed: "of")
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
        #expect(typing.now == one && one.letters == 1, "← on candidate 1: one letter back (\(typing.now)), librime's ←: \(one)")
        #expect(typing.now.candidates == (try alone("o")), "the candidates of o: \(typing.now)")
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
        for letters in [2, 1, 3, 0, 4] {
            let text = typing.composer.markedText, preedit = typing.now.preedit
            try #require(text.hasSuffix(preedit), "the panel's line ends with the code (\(text))")
            let offset = text.count - preedit.count
            let expected = try librime(Array(repeating: librimeLeft, count: code.count - letters)).where
            _ = typing.composer.placeCaret(atIndex: offset + index(afterLetters: letters, in: preedit))
            #expect(typing.now.letters == letters && typing.now == expected,
                    "a click after \(letters) letters: \(typing.now), librime's: \(expected)")
            if letters > 0, letters < code.count {
                #expect(typing.now.candidates == (try alone(String(code.prefix(letters)))), "the candidates of its letters: \(typing.now)")
            }
        }
        let offset = typing.composer.markedText.count - typing.now.preedit.count
        _ = typing.composer.placeCaret(atIndex: offset + 1)
        _ = typing.composer.placeCaret(atIndex: offset + 99)
        #expect(typing.now == (try librime([])).where, "a click past the code: its end (\(typing.now))")
        typing.press(right, "→ at the end")
        #expect(typing.now.highlighted == 1)
        let text = typing.composer.markedText, preedit = typing.now.preedit
        let effects = typing.composer.placeCaret(atIndex: text.count - preedit.count + index(afterLetters: 2, in: preedit))
        #expect(typing.now.letters == 2 && typing.now.highlighted == 0 && !typing.composer.hidesPinyinCaret,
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
        #expect(shown == (try alone("of")).first, "the candidate of of (\(typing.now))")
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
        let nextPage = try librime([pageDown], typed: "of").where
        let typing = try Typing(horizontal: false, typed: "of")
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

    /// As Wubi's: Space, a digit and Return at the end; ⌫ and Esc; a code with one candidate (x 的, z 我) waits for a pick;
    /// a fifth letter is typed on (librime's own), nothing put in by itself.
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
        #expect(try librime([(RimeKey.returnKey, 0)]).commit == code, "Return: the code as typed")
        let backspaced = try librime([(RimeKey.backSpace, 0)])
        let typing = try Typing()
        typing.press(backspaceKey, "⌫")
        #expect(typing.now == backspaced.where && typing.raw == "ofh", "⌫: \(typing.now), librime's: \(backspaced.where)")
        #expect(typing.pick(escKey) && typing.committed.isEmpty && !typing.composer.engineState.isComposing && typing.raw.isEmpty, "Esc clears")
        for (typed, word) in [("x", "的"), ("z", "我"), ("ofhia", nil)] as [(String, String?)] {
            let composer = Composer(engine: try session(), actionKey: .enter)
            composer.pinyinScheme = .quick
            var put: [String] = []
            for character in typed { put += commits(composer.handleKeyDown(key(character)).effects) }
            let expected = try librime([], typed: typed)
            #expect(put.isEmpty && composer.engineState.isComposing && Where(composer.engineState) == expected.where,
                    "\(typed): nothing goes in by itself (\(put)), \(Where(composer.engineState)), librime's: \(expected.where)")
            if let word {
                #expect(Where(composer.engineState).candidates == [word], "\(typed): \(Where(composer.engineState))")
                #expect(commits(composer.handleKeyDown(spaceKey).effects) == [word], "\(typed): Space puts \(word) in")
            }
            composer.engine?.clearComposition()
        }
    }

    /// Through a field's session (`FakeHost`) with Quick picked, in a row: the panel shows the letters typed and the caret
    /// where it is, none while browsing; a click on its line places it; no key of the code's line reaches the app, nothing
    /// goes into the field.
    static func throughASession() throws {
        var config = Config.default
        config.uiLanguage = "en"
        config.candidateLayout = .horizontal
        config.inputLanguages = [.chinese, .english]
        config.defaultInput = .chinese
        config.pinyinScheme = "quick5"
        let fixed = config
        let rime = try session()
        let ofh = try alone("ofh"), of = try alone("of")
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(rime) }
        let host = FakeHost(services: services)
        host.focus()
        for character in code { host.press(key(character)) }
        try #require(host.composer.pinyinScheme == .quick && host.composer.engineState.isComposing, "Quick typed (\(host.composer.engineState))")
        func input() -> String { String(describing: host.panel?.input) }
        /// Letters before the panel's caret, nil when none is drawn.
        func caretLetters() -> Int? {
            guard let input = host.panel?.input, let caret = input.caret else { return nil }
            return PinyinCaret.letters(before: caret, in: input.text)
        }
        let text = host.panel?.input?.text ?? ""
        #expect(typedLetters(text) == code && !text.containsHan && caretLetters() == 4, "the letters typed, the caret after them: \(input())")
        #expect(host.press(left), "←: taken")
        #expect(caretLetters() == 3 && host.panel?.rows.map(\.text) == ofh, "←: \(input())")
        #expect(host.press(right) && host.press(right), "→ →: taken")
        #expect(host.panel?.highlighted == 1 && host.panel?.input?.caret == nil, "browsing: no caret drawn (\(input()))")
        #expect(host.press(left), "← while browsing: taken")
        #expect(host.panel?.highlighted == 0 && caretLetters() == 4, "candidate 1: the caret drawn again (\(input()))")
        host.send(.placeCaret(index(afterLetters: 2, in: host.panel?.input?.text ?? "")))
        #expect(caretLetters() == 2 && host.panel?.rows.map(\.text) == of, "a click: \(input())")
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
            let line = host.panel?.input?.text ?? ""
            #expect(!line.containsHan, "\(name): the letters, no radicals (\(input()))")
        }
    }
}

@Suite(.serialized, .enabled(if: QuickCaretRime.worker != nil))
struct QuickCaretRimeWorker {
    @Test func runScenario() throws {
        let scenario = try #require(QuickCaretRime.worker)
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment[QuickCaretRime.rootKey]))
        let run = try #require(QuickCaretRime.scenarios[scenario], "unknown scenario \(scenario)")
        try run(root)
        print("QUICK_CARET_WORKER_FINISHED:\(scenario)")
    }
}

@Suite(.serialized, .enabled(if: QuickCaretRime.runs, "needs rime-ice, the Quick data and OpenCC's data (make deps)"))
struct QuickCaretRimeAcceptanceTests {
    @Test func leftAndRightMoveTheCaretOneLetter() throws { try QuickCaretRime.run("letters") }
    @Test func rightAtTheEndBrowsesThenLeftComesBack() throws { try QuickCaretRime.run("browse") }
    @Test func browsingGoesAcrossPages() throws { try QuickCaretRime.run("pages") }
    @Test func commandArrowsGoToTheStartAndTheEnd() throws { try QuickCaretRime.run("edges") }
    @Test func aClickPutsTheCaretBetweenLetters() throws { try QuickCaretRime.run("click") }
    @Test func spaceDigitsAndLettersWorkAtTheCaret() throws { try QuickCaretRime.run("picks") }
    @Test func aColumnKeepsItsKeys() throws { try QuickCaretRime.run("column") }
    @Test func whatWasThereStaysAsWubis() throws { try QuickCaretRime.run("unchanged") }
    @Test func throughASession() throws { try QuickCaretRime.run("session") }
}
