import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the auto-drafted issue report (0.7.8, PR #307), written from its spec, not from the code.
//
// S2 What is collected (never typed text):
// 1. The event trace: the last 50 input events, each its kind and a time offset: trigger typed, draft opened or closed,
//    panel shown or hidden; a key's class (letter, digit, punctuation, space, ⏎, Esc, arrow, ⌫, a modifier combo's name
//    such as ⌥ or ⇧⏎); candidates shown (count), candidate picked (index), command row picked (its kind, never a custom
//    command's name); commit (length only); AI request started / finished / failed (error kind); front app changed.
//    (What it never holds, and "paused": ReportDraftPrivacyAcceptanceTests.)
// 2. The input scheme (pinyin, shuangpin with its layout's name, zhuyin, others) and the script: a diagnostics line.
// 3. The bundle id of the app the report was started in.
// 4. Recent problems: counts and kinds from the hang and exception logs of the last 24 hours; only the kind, the time and
//    the top frames' symbol names from our own module; no paths, no user text.
// 5. The existing `IssueReport.Diagnostics` lines, unchanged.
@Suite(.serialized)
struct ReportDraftCollectedAcceptanceTests {
    /// Whether one of `lines` holds all of `words` (case-insensitive).
    static func has(_ lines: [String], _ words: String...) -> Bool {
        lines.contains { line in words.allSatisfy { line.localizedCaseInsensitiveContains($0) } }
    }

    static func missing(_ lines: [String], _ wanted: [[String]]) -> [String] {
        wanted.filter { words in !lines.contains { line in words.allSatisfy { line.localizedCaseInsensitiveContains($0) } } }
            .map { $0.joined(separator: "+") }
    }

    // MARK: 1. The event trace

    @Test func s2_1_everyKeyIsKeptAsItsClass() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig()
            rig.type("ab")
            rig.press(FakeHost.space)
            rig.type("7,")
            rig.press(FakeHost.enter)
            rig.press(backspaceKey)
            rig.press(FakeHost.down)
            rig.press(FakeHost.escape)
            rig.press(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift))
            rig.clock.advance(0.2)
            rig.host.modifiers(ModifierChange(key: .modifier(.option, .left), modifiers: [.option], timestamp: rig.clock.now))
            rig.clock.advance(0.1)
            rig.host.modifiers(ModifierChange(key: .modifier(.option, .left), modifiers: [], timestamp: rig.clock.now))
            rig.report("keys")
            let trace = try #require(rig.composer.pendingIssue?.trace)
            let wanted = [["letter"], ["digit"], ["punctuation"], ["space"], ["⏎"], ["⌫"], ["arrow"], ["esc"], ["⇧⏎"], ["⌥"]]
            #expect(Self.missing(trace, wanted).isEmpty, "the report's trace lacks \(Self.missing(trace, wanted)): \(trace)")
        }
    }

    @Test func s2_1_typingIsKeptAsDraftsCandidatesCommitsPanelsAndAppsWithTimeOffsets() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig(english: false)
            rig.type("nihao")
            rig.press(KeyEvent(keyCode: 0, characters: "2"))  // the second candidate: 拟好
            #expect(rig.host.document.hasSuffix("拟好"), "the candidate wasn't put in: \(rig.host.document)")
            rig.clock.advance(30)
            rig.host.app = "com.example.other"
            rig.host.focus()
            rig.clock.advance(1)
            rig.host.app = ReportDraftRig.app
            rig.host.focus()
            rig.composer.setInputMode(.english)
            rig.report("typing")
            let trace = try #require(rig.composer.pendingIssue?.trace)
            let wanted = [["draft opened"], ["draft closed"], ["panel shown"], ["panel hidden"], ["candidates shown", "2"],
                          ["candidate picked"], ["commit", "2"], ["front app changed"]]
            #expect(Self.missing(trace, wanted).isEmpty, "the report's trace lacks \(Self.missing(trace, wanted)): \(trace)")
            #expect(trace.contains { $0.localizedCaseInsensitiveContains("candidate picked") && $0.contains(where: \.isNumber) },
                    "a candidate picked without its place: \(trace)")
            // Each line has its time offset; the oldest was more than 30 s before the report.
            let offsets = trace.map { line -> Double? in
                line.range(of: #"[0-9]+(\.[0-9]+)?\s?s\b"#, options: .regularExpression).flatMap { Double(line[$0].filter { $0.isNumber || $0 == "." }) }
            }
            #expect(!offsets.contains(nil), "a line without a time offset: \(trace)")
            #expect((offsets.first ?? nil).map { $0 >= 30 } == true, "the first event's offset isn't how long before the report it was: \(trace)")
        }
    }

    @Test func s2_1_commandsAndAIRequestsAreKeptByKindNeverByName() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig(answers: [.draft("A rewritten line."), .httpError(429)]) {
                $0.customCommands = [CustomCommand(name: "zebra", type: .prompt, prompt: "Rewrite it more politely.")]
            }
            for text in ["hi", "yo"] {  // not the same twice: an answer kept would be used again, nothing asked
                rig.host.document += "\n"
                rig.type("@zebra " + text)
                rig.press(FakeHost.enter)
                rig.settle()
                rig.press(FakeHost.escape)
                rig.press(FakeHost.escape)
            }
            #expect(rig.requests.count == 2, "the custom command didn't ask the AI twice: \(rig.requests.count)")
            let trace = rig.traceLines
            let wanted = [["trigger"], ["command"], ["ai request started"], ["ai request finished"], ["ai request failed", "429"]]
            #expect(Self.missing(trace, wanted).isEmpty, "the trace lacks \(Self.missing(trace, wanted)): \(trace)")
            #expect(!trace.contains { $0.localizedCaseInsensitiveContains("zebra") }, "a custom command's name in the trace: \(trace)")
            #expect(!trace.contains { $0.localizedCaseInsensitiveContains("boom") }, "the server's error message in the trace: \(trace)")
        }
    }

    @Test func s2_1_theTraceKeepsOnlyTheLast50Events() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig { $0.setOrder([Language.english]) }
            var seventyFirst: TimeInterval = 0
            for index in 0..<120 {
                if index == 70 { seventyFirst = rig.clock.now + 0.2 }
                rig.press(index.isMultiple(of: 2) ? FakeHost.down : FakeHost.escape)
            }
            #expect(rig.traceEntries.count == 50, "\(rig.traceEntries.count) events kept, not the last 50")
            #expect((rig.traceEntries.first?.time ?? 0) >= seventyFirst - 0.001, "the oldest events weren't the ones dropped")
        }
    }

    // MARK: 2. The input scheme

    @Test func s2_2_theDiagnosticsSayTheSchemeAndTheScript() {
        func scheme(_ pinyin: String?, _ characters: ChineseCharacters?) -> String {
            var config = Config.default
            config.pinyinScheme = pinyin
            config.chineseCharacters = characters
            let lines = IssueReport(title: "t", diagnostics: IssueReport.Diagnostics(
                config: config, appVersion: "0.7.8", macOS: "26.1", architecture: "arm64", interfaceLanguage: "en",
                languagePacks: [], plugins: 0, extensions: 0)).lines
            return lines.first { $0.localizedCaseInsensitiveContains("scheme") } ?? "(no scheme line in \(lines))"
        }
        let cases: [(String?, ChineseCharacters?, [String])] = [
            (nil, .simplified, ["pinyin", "simplified"]),
            (PinyinScheme.xiaohe.rawValue, .simplified, ["shuangpin", "xiaohe", "simplified"]),
            (PinyinScheme.microsoft.rawValue, .taiwan, ["shuangpin", "microsoft", "traditional"]),
            (PinyinScheme.zhuyin.rawValue, .taiwan, ["zhuyin", "traditional"]),
            (PinyinScheme.wubi.rawValue, .hongkong, ["wubi", "traditional"]),
        ]
        for (pinyin, characters, words) in cases {
            let line = scheme(pinyin, characters)
            #expect(words.allSatisfy { line.localizedCaseInsensitiveContains($0) }, "\(pinyin ?? "default"), \(characters.map { "\($0)" } ?? "-"): \(line)")
        }
        #expect(!scheme(PinyinScheme.xiaohe.rawValue, .simplified).localizedCaseInsensitiveContains("zh-pinyin"))
    }

    @Test func s2_2_theReportSaysTheSchemeInUse() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig {
                $0.pinyinScheme = PinyinScheme.microsoft.rawValue
                $0.chineseCharacters = .taiwan
            }
            rig.report("scheme")
            rig.settle()
            rig.open()
            let body = try #require(rig.openedIssue?.body)
            #expect(Self.has(body.components(separatedBy: "\n"), "scheme", "shuangpin", "microsoft", "traditional"), "\(body)")
            #expect(Self.has(rig.requestTexts.joined().components(separatedBy: "\n"), "scheme", "shuangpin", "microsoft"),
                    "the AI wasn't told the scheme")
        }
    }

    // MARK: 3. The front app

    @Test func s2_3_theReportNamesTheAppItWasStartedIn() async throws {
        try await withInterfaceLanguage("en") {
            let rig = ReportDraftRig(app: "com.example.first")
            rig.type("ab")
            rig.host.app = "com.example.second"
            rig.host.focus()
            rig.report("app")
            rig.settle()
            #expect(rig.requestTexts.first?.contains("com.example.second") == true, "the AI wasn't told the app")
            rig.open()
            let body = try #require(rig.openedIssue?.body)
            #expect(body.contains("com.example.second"), "the app isn't in the report: \(body)")
            #expect(!body.contains("com.example.first"), "the app before is named as the one the report was started in")
        }
    }

    // MARK: 4. Recent problems

    @Test func s2_4_recentProblemsAreKindsTimesAndOurOwnSymbolsOnly() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        var problems = RecentProblems()
        problems.record(.hang, stack: [
            "0   libsystem_kernel.dylib        0x00000001899e4a54 mach_msg2_trap + 8",
            "1   AllInOneIME                   0x0000000104f0b2c8 $s11AllInOneIME15InputControllerC6handleyyF + 100",
            "2   /Users/someone/Library/Thing  0x0000000104f0b2c8 privateHelper + 4",
            "3   AllInOneIMECore               0x0000000105a0c3d0 $s15AllInOneIMECore8ComposerC9handleKeyyyF + 20",
        ], at: now.addingTimeInterval(-2 * 3600))
        problems.record(.exception, name: "NSRangeException", stack: [
            "0   CoreFoundation                0x000000018a1c2b2c __exceptionPreprocess + 176",
            "1   AllInOneIMEMac                0x0000000106a0c3d0 $s14AllInOneIMEMac12CandidatePanelC4drawyyF + 12",
        ], at: now.addingTimeInterval(-600))
        problems.record(.hang, stack: ["0   AllInOneIME   0x0000000104f0b2c8 $s11AllInOneIME3oldyyF + 1"],
                        at: now.addingTimeInterval(-25 * 3600))
        let lines = problems.lines(now: now)
        let text = lines.joined(separator: "\n")
        #expect(Self.has(lines, "1 hang") && Self.has(lines, "1 exception"), "the counts of the last 24 h: \(lines)")
        #expect(!text.contains("2 hang") && !text.contains("$s11AllInOneIME3oldyyF"), "a problem older than 24 h: \(lines)")
        #expect(text.contains("$s11AllInOneIME15InputControllerC6handleyyF") && text.contains("$s15AllInOneIMECore8ComposerC9handleKeyyyF")
                && text.contains("$s14AllInOneIMEMac12CandidatePanelC4drawyyF"), "our own frames' symbols: \(lines)")
        for other in ["mach_msg2_trap", "libsystem_kernel", "privateHelper", "/Users", "someone", "__exceptionPreprocess",
                      "CoreFoundation", "0x0000"] {
            #expect(!text.contains(other), "\(other) is in the recent problems: \(lines)")
        }
        // Each problem with its kind and when.
        let listed = lines.filter { $0.contains("$s") }
        #expect(listed.count == 2 && listed.allSatisfy { $0.contains(where: \.isNumber) }, "\(lines)")
        #expect(RecentProblems().lines(now: now).isEmpty, "something said of no problems")
    }

    @Test func s2_4_theRecentProblemsGoToTheAIAndIntoTheReport() async throws {
        try await withInterfaceLanguage("en") {
            let now = Date()
            var problems = RecentProblems()
            problems.record(.hang, stack: ["1   AllInOneIME   0x0000000104f0b2c8 $s11AllInOneIME15InputControllerC6handleyyF + 100"],
                            at: now.addingTimeInterval(-60))
            let lines = problems.lines(now: now)
            let rig = ReportDraftRig(problems: lines)
            rig.report("hangs")
            rig.settle()
            #expect(lines.allSatisfy { line in rig.requestTexts.first?.contains(line) == true }, "the AI wasn't told \(lines)")
            rig.open()
            let body = try #require(rig.openedIssue?.body)
            #expect(lines.allSatisfy { body.contains($0) }, "the report lacks \(lines): \(body)")
        }
    }

    // MARK: 5. The diagnostics as they were

    @Test func s2_5_theExistingDiagnosticsLinesAreUnchanged() {
        var diagnostics = IssueReport.Diagnostics(
            appVersion: "0.7.8", macOS: "26.1", architecture: "arm64", interfaceLanguage: "system (en)",
            inputLanguages: ["zh", "en"], languagePacks: ["zh-pinyin 1.0.0"], provider: "anthropic", model: "claude-haiku-4-5",
            actionKey: "optionTap", customCommands: 2, plugins: 1, extensions: 3, redaction: true)
        diagnostics.appProfiles = 4
        // As 0.7.7 listed them (IssueReport.lines before this change).
        func old(_ d: IssueReport.Diagnostics) -> [String] {
            let lines = [
                "AllInOneIME: \(d.appVersion)",
                "macOS: \(d.macOS) (\(d.architecture))",
                "Interface language: \(d.interfaceLanguage)",
                "Input languages: " + (d.inputLanguages.isEmpty ? "-" : d.inputLanguages.joined(separator: ", ")),
                "Language packs: " + (d.languagePacks.isEmpty ? "none" : d.languagePacks.joined(separator: ", ")),
                "AI provider: \(d.provider)" + (d.model.map { " (\($0))" } ?? ""),
                "Hide sensitive info: " + (d.redaction ? "on" : "off"),
                "Action key: \(d.actionKey)",
                "Custom commands: \(d.customCommands), plugins: \(d.plugins), extensions: \(d.extensions)",
            ]
            return d.appProfiles > 0 ? lines + ["Apps with their own settings: \(d.appProfiles)"] : lines
        }
        let scheme = { (line: String) in line.localizedCaseInsensitiveContains("input scheme") }
        #expect(IssueReport(title: "t", diagnostics: diagnostics).lines.filter { !scheme($0) } == old(diagnostics))
        // From the settings too: the lines there were, as they were, and the scheme's besides.
        var config = Config.default
        config.customCommands = [CustomCommand(name: "mine", type: .prompt, prompt: "x")]
        let fromSettings = IssueReport.Diagnostics(config: config, appVersion: "0.7.8", macOS: "26.1", architecture: "arm64",
                                                   interfaceLanguage: "en", languagePacks: [], plugins: 0, extensions: 0)
        let lines = IssueReport(title: "t", diagnostics: fromSettings).lines
        #expect(lines.filter { !scheme($0) } == old(fromSettings))
        #expect(lines.filter(scheme).count == 1, "\(lines)")
    }
}
