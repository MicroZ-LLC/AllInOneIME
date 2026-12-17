import Foundation
import Testing

// Acceptance tests for 0.7.9 "read the front window in apps built on a Chromium web view (Microsoft Teams)", R2 and R4,
// the part only the sources show, written from the spec by a separate agent (AGENTS.md rule 11): the implementer never
// edits this file; if a test looks wrong, say so in the PR. What they ask lives in the input method's executable target
// (Accessibility, AppKit), which a test can't load: its sources are read without comments (`AuditCSource`, with the
// helpers of FollowUpFront078SourceOrderTests). The rule itself is tested in WebViewApps079AcceptanceTests.swift.
//
// R2. Where the shell wakes a Chromium browser's tree with AXEnhancedUserInterface for a read the user asked for, a web
//     view host is woken the same way, by one rule written once, `ChromiumApps.Known.wakesWithEnhancedUserInterface(_:)`
//     (declared once, in the Mac library), not a copy per call site. Each of the places asks it itself, and none asks
//     `ChromiumApps.isBrowser` (or `isWebViewHost`, which would be the rule copied) any more:
//       FrontContextReader.swift: the read that wakes the page (`read(app:pid:pointer:)`): the wake, its release, the
//         longer budget (`wokenBudget`) and the wait for the focused element (`builtFocus`), each by the rule;
//       PageContextReader.swift: the left-over release at launch (`releaseLeftOver`).
//     The spec's first list had a third place, the selection read after a key (SelectedText.swift,
//     `readSelectionAfterKey`); Addendum 2's R9 takes it out: that read treats a web view host as before 0.7.9, as an
//     app that is not Chromium, and only a Chromium browser's wakes the page there. Tested by behaviour, in
//     WebViewApps079SelectionTests.swift, not here.
// R4 (reworded in Addendum 2). AXEnhancedUserInterface is set in a web view host only by a read of the front window:
//     the rule is asked in those two files only (and, until R9 is in, SelectedText.swift), the page tree is woken
//     (`PageContextReader.wake(`) in the files that wake it today only, and every read there that wakes it lets it go
//     (a `defer` with `PageContextReader.release(`). WebViewApps079SelectionTests.swift shows by behaviour that a web
//     view host's window read sets the switch and lets it go.

struct WebViewApps079SourceTests {
    typealias Source = FollowUpFront078Source

    static let rule = "wakesWithEnhancedUserInterface"
    /// The places that wake a page's tree by the rule (from the repository's root): the window's read and the left-over
    /// release (R2, with Addendum 2's R9).
    static let readers = ["FrontContextReader.swift", "PageContextReader.swift"].map { "\(Source.executable)/\($0)" }
    /// The selection read after a key: a browser's wakes the page; whether it asks the rule is R9's (see the header).
    static let selectionRead = "\(Source.executable)/SelectedText.swift"
    /// The files whose reads wake the page and must let it go: the window's read, and a browser's selection read.
    static let wakingReads = ["FrontContextReader.swift", "SelectedText.swift"].map { "\(Source.executable)/\($0)" }

    /// Whether `code` calls the rule, its declaration left out.
    static func asksRule(_ code: some StringProtocol) -> Bool {
        let calls = String(code).replacingOccurrences(of: #"\bfunc\s+\#(rule)\b"#, with: "", options: .regularExpression)
        return calls.range(of: #"\b\#(rule)\s*\("#, options: .regularExpression) != nil
    }

    /// Whether `code` names `word` (a call, or a function passed as a value).
    static func names(_ word: String, in code: some StringProtocol) -> Bool {
        String(code).range(of: #"\b\#(word)\b"#, options: .regularExpression) != nil
    }

    /// The Swift files under `folder` (from the repository's root), every level down.
    static func swiftFiles(under folder: String) throws -> [String] {
        let root = AuditCSource.root.appendingPathComponent(folder)
        let paths = try #require(FileManager.default.subpaths(atPath: root.path), "no \(folder)")
        return paths.filter { $0.hasSuffix(".swift") }.sorted().map { "\(folder)/\($0)" }
    }

    /// The functions of `file` whose body has `needle`.
    static func functions(in file: String, containing needle: String) throws -> [Source.Function] {
        try Source.functions(in: file).filter { $0.body.contains(needle) }
    }

    // MARK: - R2. One rule, asked by the window's read and the left-over release

    @Test func r2_theWindowsReadAndTheLeftOverReleaseAskTheOneRuleAndNotIsBrowser() throws {
        for file in Self.readers {
            let code = try AuditCSource.code(file)
            #expect(Self.asksRule(code), "\(file) doesn't ask ChromiumApps.Known.\(Self.rule)(_:)")
            #expect(!Self.names("isBrowser", in: code), "\(file) still asks ChromiumApps.isBrowser")
            #expect(!Self.names("isWebViewHost", in: code), "\(file) asks isWebViewHost itself: the rule copied at a call site")
        }
    }

    @Test func r2_theRuleIsWrittenOnceInTheMacLibrary() throws {
        var declared: [String] = []
        for file in try Self.swiftFiles(under: "Sources") {
            let code = try AuditCSource.code(file)
            let count = AuditCSource.positions(of: "func \(Self.rule)", in: code).count
            declared += Array(repeating: file, count: count)
        }
        #expect(declared.count == 1, "\(Self.rule) declared \(declared.count) times: \(declared)")
        #expect(declared.allSatisfy { $0.hasPrefix("Sources/AllInOneIMEMac/") }, "declared outside the Mac library: \(declared)")
    }

    /// FrontContextReader's read that wakes the page: the wake, its release, the longer budget and the wait for the
    /// focused element are each the rule's, asked there or kept in a constant the read set from it.
    @Test func r2_frontContextReaderWakesWaitsAndBudgetsByTheRule() throws {
        let file = "\(Source.executable)/FrontContextReader.swift"
        let read = try #require(try Self.functions(in: file, containing: "PageContextReader.wake(").first,
                                "FrontContextReader.swift no longer wakes the page")
        let code = read.body
        let kept = try NSRegularExpression(pattern: #"\blet\s+(\w+)\s*=[^\n]*\b\#(Self.rule)\s*\("#)
        let name = kept.firstMatch(in: code, range: NSRange(code.startIndex..., in: code))
            .flatMap { Range($0.range(at: 1), in: code) }.map { String(code[$0]) }
        func byRule(_ text: some StringProtocol) -> Bool {
            Self.asksRule(text) || name.map { Self.names($0, in: text) } == true
        }
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        func line(with needle: String) -> (index: Int, text: Substring)? {
            lines.firstIndex { $0.contains(needle) }.map { ($0, lines[$0]) }
        }
        let wake = try #require(line(with: "PageContextReader.wake("))
        let previous = wake.index > 0 ? lines[wake.index - 1] : ""
        #expect(byRule(wake.text) || byRule(previous), "\(read.name): the page isn't woken by the rule: \(wake.text)")
        let budget = try #require(line(with: "wokenBudget"), "\(read.name): no longer waits wokenBudget")
        #expect(byRule(budget.text), "\(read.name): wokenBudget isn't chosen by the rule: \(budget.text)")
        let focus = try #require(line(with: "builtFocus("), "\(read.name): no longer waits for the built focus")
        #expect(byRule(focus.text), "\(read.name): builtFocus isn't chosen by the rule: \(focus.text)")
        let releases = try AuditCSource.positions(of: "defer", in: code).map { try AuditCSource.block(code, from: $0) }
            .filter { $0.contains("PageContextReader.release(") }
        #expect(releases.contains { byRule($0) }, "\(read.name): the page isn't let go by the rule: \(releases)")
    }

    /// The left-over release at launch turns the switch off for a process the rule says yes for.
    @Test func r2_theLeftOverReleaseAsksTheRule() throws {
        let file = "\(Source.executable)/PageContextReader.swift"
        let release = try #require(try Source.functions(in: file).first { $0.name == "releaseLeftOver" }, "no releaseLeftOver")
        #expect(Self.asksRule(release.body), "releaseLeftOver doesn't ask \(Self.rule)")
        #expect(!Self.names("isBrowser", in: release.body), "releaseLeftOver still asks isBrowser")
        #expect(Source.calls("turnOff", in: release.body), "releaseLeftOver no longer turns the switch off")
    }

    // MARK: - R4. No switch outside a read the user asked for

    /// The rule is asked by the window's read and the left-over release, and nowhere else but the selection read after a
    /// key (whose answer for a web view host is R9's: WebViewApps079SelectionTests.swift).
    @Test func r4_theRuleIsAskedByTheWindowsReadAndTheLeftOverReleaseOnly() throws {
        let askers = Set(try Self.swiftFiles(under: Source.executable).filter { Self.asksRule(try AuditCSource.code($0)) })
        #expect(askers.isSuperset(of: Self.readers), "the rule asked by \(askers.sorted()), not by each of \(Self.readers)")
        #expect(askers.isSubset(of: Self.readers + [Self.selectionRead]),
                "the rule asked by \(askers.sorted()), beyond \(Self.readers) (and \(Self.selectionRead))")
    }

    @Test func r4_thePageTreeIsWokenWhereItIsTodayOnly() throws {
        let today = ["FrontContextReader.swift", "InputController.swift", "SelectedText.swift", "main.swift"]
            .map { "\(Source.executable)/\($0)" }
        let wakers = try Self.swiftFiles(under: Source.executable)
            .filter { try AuditCSource.code($0).contains("PageContextReader.wake(") }
        #expect(Set(wakers) == Set(today), "the page tree woken in \(wakers.sorted()), today in \(today)")
    }

    @Test func r4_eachReadThatWakesThePageLetsItGo() throws {
        for file in Self.wakingReads {
            let wakers = try Self.functions(in: file, containing: "PageContextReader.wake(")
            #expect(!wakers.isEmpty, "\(file) no longer wakes the page")
            for function in wakers {
                let code = function.body
                let releases = try AuditCSource.positions(of: "defer", in: code).map { try AuditCSource.block(code, from: $0) }
                #expect(releases.contains { $0.contains("PageContextReader.release(") },
                        "\(file) \(function.name): the page isn't let go in a defer")
            }
        }
    }
}
