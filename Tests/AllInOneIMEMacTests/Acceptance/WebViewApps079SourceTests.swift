import Foundation
import Testing

struct WebViewApps079SourceTests {
    typealias Source = FollowUpFront078Source

    static let rule = "wakesWithEnhancedUserInterface"
    static let readers = ["FrontContextReader.swift", "PageContextReader.swift"].map { "\(Source.executable)/\($0)" }
    static let selectionRead = "\(Source.executable)/SelectedText.swift"
    static let wakingReads = ["FrontContextReader.swift", "LarkLikeReader.swift", "SelectedText.swift"].map { "\(Source.executable)/\($0)" }

    static func asksRule(_ code: some StringProtocol) -> Bool {
        let calls = String(code).replacingOccurrences(of: #"\bfunc\s+\#(rule)\b"#, with: "", options: .regularExpression)
        return calls.range(of: #"\b\#(rule)\s*\("#, options: .regularExpression) != nil
    }

    static func names(_ word: String, in code: some StringProtocol) -> Bool {
        String(code).range(of: #"\b\#(word)\b"#, options: .regularExpression) != nil
    }

    static func swiftFiles(under folder: String) throws -> [String] {
        let root = AuditCSource.root.appendingPathComponent(folder)
        let paths = try #require(FileManager.default.subpaths(atPath: root.path), "no \(folder)")
        return paths.filter { $0.hasSuffix(".swift") }.sorted().map { "\(folder)/\($0)" }
    }

    static func functions(in file: String, containing needle: String) throws -> [Source.Function] {
        try Source.functions(in: file).filter { $0.body.contains(needle) }
    }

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

    @Test func r2_theLeftOverReleaseAsksTheRule() throws {
        let file = "\(Source.executable)/PageContextReader.swift"
        let release = try #require(try Source.functions(in: file).first { $0.name == "releaseLeftOver" }, "no releaseLeftOver")
        #expect(Self.asksRule(release.body), "releaseLeftOver doesn't ask \(Self.rule)")
        #expect(!Self.names("isBrowser", in: release.body), "releaseLeftOver still asks isBrowser")
        #expect(Source.calls("turnOff", in: release.body), "releaseLeftOver no longer turns the switch off")
    }

    @Test func r4_theRuleIsAskedByTheWindowsReadAndTheLeftOverReleaseOnly() throws {
        let askers = Set(try Self.swiftFiles(under: Source.executable).filter { Self.asksRule(try AuditCSource.code($0)) })
        #expect(askers.isSuperset(of: Self.readers), "the rule asked by \(askers.sorted()), not by each of \(Self.readers)")
        #expect(askers.isSubset(of: Self.readers + [Self.selectionRead]),
                "the rule asked by \(askers.sorted()), beyond \(Self.readers) (and \(Self.selectionRead))")
    }

    @Test func r4_thePageTreeIsWokenWhereItIsTodayOnly() throws {
        let today = ["FrontContextReader.swift", "InputController.swift", "LarkLikeReader.swift", "SelectedText.swift", "main.swift"]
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
