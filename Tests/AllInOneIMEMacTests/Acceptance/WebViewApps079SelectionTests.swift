import AllInOneIMETestSupport
import Foundation
import Testing

// Acceptance tests for 0.7.9's Addendum 2 (2026-12-17, after the independent review of the Mac half), R9 and the
// reworded R4, written from the spec by a separate agent (AGENTS.md rules 11 and 20): the implementer never edits this
// file or its child (WebViewApps079SelectionChild.swift); if a test looks wrong, say so in the PR. R10 is in
// WebViewApps079ListingTests.swift.
//
// R9. The selection read that follows a key (the "@" that starts a draft: `FieldReading.read` with `.selection`, then
//     `readSelectionAfterKey`) treats a web view host exactly as it did before 0.7.9, as an app that is not Chromium:
//     where the field's text client told its caret (a range with a location), it is believed and nothing follows the
//     key; where it told none, the read that follows does not set `AXEnhancedUserInterface` (no page-tree switch, no
//     wait for the tree). A Chromium browser and an Electron app keep today's behaviour. So R4's "typing in Teams sets
//     nothing" holds for the magic key itself.
// R4, reworded. `AXEnhancedUserInterface` is set in a web view host only by a read of the front window (the one the
//     user picks, and the read-ahead on a typing pause after "@ " and words, which every Chromium browser gets too). It
//     is never left on after the read.
//
// Reproductions (rule 20): the two R9 tests fail on the branch they were written on, for the reason the spec gives: a
// web view host counts as Chromium for the selection read after a key (`chromiumApp` is `ChromiumApps.Known.isChromium`,
// which is true for it, so `SelectedText.mayBeUntold` doesn't believe its caret; and `readSelectionAfterKey` takes the
// page tree's read, `SelectedText.readInBrowser`, by `wakesWithEnhancedUserInterface`, which says yes for it). The other
// tests are guards that pass before and after: a Chromium browser and an Electron app keep today's read after the key,
// and a web view host's window read still sets the switch and lets it go (R2, R4).
//
// How: what decides lives in the input method's executable target, which a test can't load. As the Obsidian suites do
// (ObsidianAcceptanceHarness.swift), all of Sources/AllInOneIME is compiled into a child process with only main.swift's
// dispatch replaced, and Accessibility answered by ObsidianChild's C stand-ins (every call recorded, nothing reaches a
// real app). The controller runs as shipped: its `chromiumApp` and `electronApp`, `fieldReading`, the password check
// and `readSelectionAfterKey` are the product's own, and the app's kind is told by the product's
// `AllInOneIMEInputController.chromiumApps` from a bundle. Two answers of the system are changed in the child, nothing
// else: the app's id is told to run in the Dock's process (`+[NSRunningApplication
// runningApplicationsWithBundleIdentifier:]`), and that process's bundle (`-bundleURL`) is a bundle made up in the
// child's home with the app's frameworks (Teams's Contents/Frameworks as measured: MSWebView2.framework). The field
// tells IMK its caret at its start ({0, 0}) or no range at all; Accessibility tells its focused element, a text area,
// with "hello" selected (a Chromium page's field often tells IMK no selection with one), and the page-tree switch off
// and readable. As the field takes the focus the app's tree is awake, so its password check tells no password field (the
// focused element has no subrole) and "~" (the command trigger here; "@" by default) reads the selection with the key.
// Then, in a web view host and a Chromium browser, the tree is let go: the app's own element tells no focused element
// until `AXEnhancedUserInterface` is set true on it (its page tree built only then, as measured in Teams), while the
// system-wide element tells the field all the while. So a read that takes the switch waits for it (and is seen to set
// it, whatever the threads' timing), and one that doesn't finds the field system-wide, as before 0.7.9.

/// The child: compiled once for every test of the suite, run once per way.
enum WebViewApps079SelectionChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    /// What a run said ("KV <key> <base64>" lines).
    struct Report: CustomStringConvertible {
        var values: [String: String]
        subscript(key: String) -> String? { values[key] }
        var description: String { values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: "\n") }
    }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    /// The child run in `way` (`select:<webview|chrome|electron>:<caret|norange>`, `front:webview`).
    static func run(_ way: String) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = TestScratch.temporary("webview-selection-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let log = home.appendingPathComponent("output.log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [way]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path,
            "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent",
        ]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(90)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        let output = { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "the child (\(way)) didn't finish in 90 s:\n\(output())")
        }
        let status = process.terminationReason == .uncaughtSignal ? 128 + process.terminationStatus : process.terminationStatus
        var values: [String: String] = [:]
        for line in output().split(separator: "\n") where line.hasPrefix("KV\t") {
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3 else { continue }
            values[String(parts[1])] = Data(base64Encoded: String(parts[2])).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        }
        guard status == 0, values["FAIL"] == nil else {
            throw Failure(description: "the child (\(way)) failed (\(status)): \(values["FAIL"] ?? "")\n\(output())")
        }
        guard !values.isEmpty else { throw Failure(description: "the child (\(way)) told nothing:\n\(output())") }
        return Report(values: values)
    }

    /// Sources/AllInOneIME with main.swift's dispatch replaced by `swift`, and the C stand-ins linked in ahead of the
    /// system's Accessibility.
    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("webview-selection-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let stubFile = scratch.appendingPathComponent("Stubs.c"), stubObject = scratch.appendingPathComponent("Stubs.o")
        try (ObsidianChild.stubs + extraStubs).write(to: stubFile, atomically: true, encoding: .utf8)
        let clang = Process()
        clang.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        clang.arguments = ["clang", "-c", "-w", stubFile.path, "-o", stubObject.path]
        let clangLog = scratch.appendingPathComponent("clang.log")
        fm.createFile(atPath: clangLog.path, contents: nil)
        let clangHandle = try FileHandle(forWritingTo: clangLog)
        defer { try? clangHandle.close() }
        (clang.standardOutput, clang.standardError) = (clangHandle, clangHandle)
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else {
            throw Failure(description: "compiling the C stand-ins failed:\n\((try? String(contentsOf: clangLog, encoding: .utf8)) ?? "")")
        }
        let executable = scratch.appendingPathComponent("webview-selection")
        let result = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                                extraObjects: [stubObject.path], executable: executable, timeout: 900)
        guard result.status == 0 else {
            let errors = result.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n"
                          + (errors.isEmpty ? result.output : errors.joined(separator: "\n")))
        }
        return executable
    }
}

@Suite(.serialized)
struct WebViewApps079SelectionTests {
    typealias Report = WebViewApps079SelectionChild.Report

    /// What the field tells IMK of where it is: its caret ({0, 0}), or no range.
    enum Tells: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case caret, norange
        var testDescription: String { self == .caret ? "the field tells its caret" : "the field tells no range" }
    }

    /// How each kind of app is told by the product (`AllInOneIMEInputController.chromiumApps`) over the bundle the child
    /// made for it: the run's premise.
    static let kinds = [
        "webview": "browser=false chromium=true electron=false webViewHost=true",
        "chrome": "browser=true chromium=true electron=false webViewHost=false",
        "electron": "browser=false chromium=true electron=true webViewHost=false",
    ]

    /// The trigger pressed in `kind`'s field telling `tells`, the read that followed settled.
    static func select(_ kind: String, _ tells: Tells) throws -> Report {
        let report = try WebViewApps079SelectionChild.run("select:\(kind):\(tells.rawValue)")
        premise(report, kind: kind)
        return report
    }

    /// The run is the one it stands for: the app told as its kind, the trigger taken and a draft started, the field told
    /// no password field by then (else nothing would be read with the key), the window in front never asked for (the
    /// only other read that wakes a page tree), nothing still waited for at the end.
    static func premise(_ report: Report, kind: String) {
        #expect(report["kind"] == kinds[kind], "premise: the app isn't told as a \(kind) app: \(report["kind"] ?? "?")")
        #expect(report["handled"] == "true" && report["composing"] == "true", "premise: the trigger started no draft: \(report)")
        #expect(report["frontAsked"] == "0", "premise: the window in front was asked for: \(report)")
        #expect(report["pendingAtEnd"] == "false", "premise: the draft still waits for a selection at the end: \(report)")
    }

    // MARK: - R9, reproductions: a web view host's selection read after the key is a non-Chromium app's

    /// (a) The field told its caret: believed, nothing follows the key (no selection read by Accessibility, no draft
    /// waiting for one, no page-tree switch), and the draft starts on no selection. Fails today: a web view host counts as
    /// Chromium, so a read follows (`FieldContext.selectionFollows` true), wakes its page tree and takes "hello".
    @Test func r9_aWebViewHostBelievesTheCaretItsFieldTells() throws {
        let report = try Self.select("webview", .caret)
        #expect(report["pendingAfterKey"] == "false",
                "a web view host's field told its caret, and a selection read still follows the key (selectionFollows): \(report)")
        #expect(report["selectedTextReadsAfterKey"] == "0", "the selection was read by Accessibility after the key: \(report)")
        #expect(report["enhancedSets"] == "", "the trigger set AXEnhancedUserInterface in a web view host: \(report)")
        #expect(report["selection"] == "", "the draft took a selection the field didn't tell: \(report)")
    }

    /// (b) The field told no range: a read follows, as in any app, and takes the selection by Accessibility (the
    /// system-wide element tells the field), but never through the page-tree switch: `AXEnhancedUserInterface` neither
    /// read nor set (`PageContextReader.wake` not asked), so not waited for either. Fails today: the read is
    /// `SelectedText.readInBrowser`, which wakes the page tree.
    @Test func r9_aWebViewHostsReadAfterTheKeySetsNoPageTreeSwitch() throws {
        let report = try Self.select("webview", .norange)
        #expect(report["pendingAfterKey"] == "true", "premise: no selection read follows a key whose field told no range: \(report)")
        #expect(report["enhancedSets"] == "" && report["enhancedReads"] == "0",
                "the selection read after the key in a web view host took the page-tree switch (AXEnhancedUserInterface): \(report)")
        #expect(report["manualSets"] == "0", "a web view host's tree was woken as an Electron app's (AXManualAccessibility): \(report)")
        #expect(report["selection"] == "hello", "the read after the key no longer takes the selection by Accessibility: \(report)")
    }

    // MARK: - R9, guards: a Chromium browser and an Electron app as today

    /// A Chromium browser (Chrome, told by its id), whatever the field tells: a read follows the key, through the page
    /// tree (`AXEnhancedUserInterface` set, then off again), and takes the selection; no Electron wake.
    @Test(arguments: Tells.allCases)
    func r9_aChromiumBrowserKeepsTodaysReadAfterTheKey(tells: Tells) throws {
        let report = try Self.select("chrome", tells)
        let sets = (report["enhancedSets"] ?? "").split(separator: ",")
        #expect(report["pendingAfterKey"] == "true", "Chrome: no selection read follows the key: \(report)")
        #expect(sets.first == "true" && sets.last == "false", "Chrome: the page tree isn't woken for the read, or is left on: \(report)")
        #expect(report["manualSets"] == "0", "Chrome's tree was woken as an Electron app's: \(report)")
        #expect(report["selection"] == "hello", "Chrome: the selection read after the key wasn't taken: \(report)")
    }

    /// An Electron app, whatever the field tells: a read follows the key, its tree woken with `AXManualAccessibility`
    /// (as its field took the focus, once per process), never with `AXEnhancedUserInterface`, and takes the selection.
    @Test(arguments: Tells.allCases)
    func r9_anElectronAppKeepsTodaysReadAfterTheKey(tells: Tells) throws {
        let report = try Self.select("electron", tells)
        #expect(report["pendingAfterKey"] == "true", "an Electron app: no selection read follows the key: \(report)")
        #expect(report["enhancedSets"] == "" && report["enhancedReads"] == "0",
                "an Electron app took the page-tree switch (AXEnhancedUserInterface): \(report)")
        #expect((Int(report["manualSets"] ?? "") ?? 0) >= 1, "an Electron app's tree was never woken (AXManualAccessibility): \(report)")
        #expect(report["focusReadsAfterKey"] != "0", "an Electron app's focused element wasn't asked after the key: \(report)")
        #expect(report["selection"] == "hello", "an Electron app: the selection read after the key wasn't taken: \(report)")
    }

    // MARK: - R2 and R4, guard: a web view host's window read sets the switch and lets it go

    /// The window in front read in a web view host, as the session asks the Mac for it (`SessionServices.frontContext`):
    /// its page tree woken with `AXEnhancedUserInterface` (R2), and the switch off again once the read is over (R4).
    @Test func r2_r4_aWebViewHostsWindowReadSetsTheSwitchAndLetsItGo() throws {
        let report = try WebViewApps079SelectionChild.run("front:webview")
        #expect(report["kind"] == Self.kinds["webview"], "premise: the app isn't told as a web view host: \(report["kind"] ?? "?")")
        #expect(report["front"]?.hasPrefix("not done") == false, "premise: the window's read didn't end: \(report)")
        let sets = (report["enhancedSets"] ?? "").split(separator: ",")
        #expect(sets.first == "true", "a web view host's window read didn't set AXEnhancedUserInterface: \(report)")
        #expect(sets.last == "false", "a web view host's window read left AXEnhancedUserInterface on: \(report)")
    }
}
