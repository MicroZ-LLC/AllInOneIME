import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime
#if canImport(Darwin)
import Darwin
#endif

enum PinyinCaretDisplayRime {
    static let typed = "zheshixitongpinyin"
    static let syllables = ["zhe", "shi", "xi", "tong", "pin", "yin"]
    static let whole = syllables.joined(separator: " ")

    typealias R = PinyinCaretRime
    static let librimeLeft: R.LibrimeKey = (RimeKey.left, 0)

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

    static func drawn(_ text: String?, _ caret: Int?) -> String {
        guard let text else { return "nil" }
        guard let caret, caret >= 0, caret <= text.count else { return "\"\(text)\" (no caret)" }
        return "\"\(text.prefix(caret))|\(text.dropFirst(caret))\""
    }

    static func candidates(after keys: Int, typed: String, session: () throws -> RimeSession) throws -> [String] {
        try R.librime(Array(repeating: librimeLeft, count: typed.count - keys), typed: typed, session: session).where.candidates
    }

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
        var lettersBeforeCaret: Int {
            PinyinCaret.letters(before: host.composer.engineState.cursor, in: host.composer.engineState.preedit)
        }

        func press(_ key: KeyEvent, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(host.press(key), "\(what): taken, not the app's", sourceLocation: sourceLocation)
            #expect(host.document.isEmpty && host.marked.isEmpty && host.composer.engineState.isComposing
                        && host.composer.engine?.rawInput == typed,
                    "\(what): nothing put in (\(host.document)), the keys as typed (\(host.composer.engine?.rawInput ?? "-"))",
                    sourceLocation: sourceLocation)
        }

        func click(_ index: Int) { host.send(.placeCaret(index)) }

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

        func expectCaret(after letters: Int, _ what: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
            try expect(PinyinCaretDisplayRime.line(syllables, caretAfter: letters), keys: letters, what, sourceLocation: sourceLocation)
        }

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

        func expectOpenRows(_ what: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
            let rows = try #require(host.composer.candidateRows, "\(what): the rows open", sourceLocation: sourceLocation)
            let above = rows.pages.prefix(rows.current).map(\.candidates.count).reduce(0, +)
            let shown = rows.pages.flatMap(\.candidates).map(\.text)
            #expect(host.panel?.rows.map(\.text) == shown && host.panel?.highlighted == above + host.composer.engineState.highlighted,
                    "\(what): the panel \(self.rows) (highlight \(String(describing: host.panel?.highlighted))), the open rows \(shown)",
                    sourceLocation: sourceLocation)
        }

        func expectBrowsing(_ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
            #expect(input?.text == whole && input?.caret == nil, "\(what): the line \(shown), the whole pinyin and no caret wanted",
                    sourceLocation: sourceLocation)
            #expect(host.composer.markedText == whole, "\(what): the composer's \(host.composer.markedText)", sourceLocation: sourceLocation)
        }
    }
}

extension RimeEngineTests {
    @Suite(.enabled(if: PinyinCaretRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    struct PinyinCaretDisplayRimeAcceptanceTests {
        typealias D = PinyinCaretDisplayRime
        typealias R = PinyinCaretRime
        static let letters = D.typed.count

        @Test func theLineIsInSyllablesWithTheCaretAtTheEnd() throws {
            let field = try D.Field()
            try field.expectCaret(after: Self.letters, "typed")
            #expect(field.rows.first == "这是系统拼音", "\(field.rows)")
        }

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

        @Test func theCandidatesFollowTheTextBeforeTheCaret() throws {
            let field = try D.Field()
            for _ in 0..<3 { field.press(R.left, "←") }
            field.press(R.right, "→ into tong")
            try field.expectCaret(after: 9, "→ into tong")
            #expect(field.rows.first == "这是系统", "t|o n g: \(field.rows)")
        }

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
            try field.expectOpenRows("↓ with the caret inside tong")
            field.press(upKey, "↑ back")
            try field.expectOpenRows("↑ back on the first row")
            let shown = field.shown, rows = field.rows
            field.press(R.left, "← on the first cell of the open rows")
            #expect(field.shown == shown && field.rows == rows && field.host.panel?.highlighted == 0 && field.lettersBeforeCaret == 9,
                    "← on the first cell of the open rows changes nothing: \(field.shown) \(field.rows), was \(shown) \(rows)")
            try field.expectOpenRows("← on the first cell")
            field.press(escKey, "Esc: one row")
            #expect(!field.host.composer.candidatesExpanded, "Esc: one row")
            try field.expectCaret(after: 9, "↑ back on the first page")
        }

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

        @Test func optionArrowsKeepTheirSyllableSteps() throws {
            let field = try D.Field()
            field.press(R.optionLeft, "⌥←")
            try field.expectCaret(after: 15, "⌥←")
            field.press(R.optionLeft, "⌥← again")
            try field.expectCaret(after: 12, "⌥← again")
            field.press(R.optionRight, "⌥→")
            try field.expectCaret(after: 15, "⌥→")
        }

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

        @Test func aColumnKeepsLeftAndRightForThePage() throws {
            let field = try D.Field(horizontal: false)
            field.press(R.right, "→ in a column")
            #expect(field.host.composer.engineState.pageNumber == 1, "→ in a column: the next page")
            field.press(R.left, "← in a column")
            try field.expectCaret(after: Self.letters, "← in a column: the first page again")
        }
    }
}

enum PinyinCaretDisplayWorker {
    static let workerKey = "ALLINONEIME_PINYIN_DISPLAY_WORKER"
    static let rootKey = "ALLINONEIME_PINYIN_DISPLAY_ROOT"
    static var worker: String? { ProcessInfo.processInfo.environment[workerKey] }
    typealias D = PinyinCaretDisplayRime
    typealias R = PinyinCaretRime

    static let xiaohe = "veuixitspbyb"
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

    static func session(_ scheme: PinyinScheme) throws -> RimeSession {
        let session = try #require(RimeService.shared.makeSession())
        try #require(session.selectSchema(scheme.schema), "couldn't select \(scheme.schema)")
        return session
    }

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

@Suite(.serialized, .enabled(if: PinyinCaretDisplayWorker.runs, "needs rime-ice, the Zhuyin and Wubi data and OpenCC's data (make deps)"))
struct PinyinCaretDisplayRimeAcceptanceTests {
    @Test func doublePinyinShowsSyllablesAndMovesAKeyAtATime() throws { try PinyinCaretDisplayWorker.run("xiaohe") }
    @Test func zhuyinShowsSyllablesAndMovesAKeyAtATime() throws { try PinyinCaretDisplayWorker.run("zhuyin") }
    @Test func wubiKeepsItsLetters() throws { try PinyinCaretDisplayWorker.run("wubi") }
}
