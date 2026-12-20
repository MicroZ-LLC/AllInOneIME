import AllInOneIMETestSupport
import Foundation
import Testing

enum WebViewApps079SelectionChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    struct Report: CustomStringConvertible {
        var values: [String: String]
        subscript(key: String) -> String? { values[key] }
        var description: String { values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: "\n") }
    }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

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
        try (ObsidianChild.stubs + extraStubs + LarkFrontContextChild.stubs + LarkWebAreaWaitChild.stubs).write(to: stubFile, atomically: true, encoding: .utf8)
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

    enum Tells: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case caret, norange
        var testDescription: String { self == .caret ? "the field tells its caret" : "the field tells no range" }
    }

    static let kinds = [
        "webview": "browser=false chromium=true electron=false webViewHost=true",
        "chrome": "browser=true chromium=true electron=false webViewHost=false",
        "electron": "browser=false chromium=true electron=true webViewHost=false",
    ]

    static func select(_ kind: String, _ tells: Tells) throws -> Report {
        let report = try WebViewApps079SelectionChild.run("select:\(kind):\(tells.rawValue)")
        premise(report, kind: kind)
        return report
    }

    static func premise(_ report: Report, kind: String) {
        #expect(report["kind"] == kinds[kind], "premise: the app isn't told as a \(kind) app: \(report["kind"] ?? "?")")
        #expect(report["handled"] == "true" && report["composing"] == "true", "premise: the trigger started no draft: \(report)")
        #expect(report["frontAsked"] == "0", "premise: the window in front was asked for: \(report)")
        #expect(report["pendingAtEnd"] == "false", "premise: the draft still waits for a selection at the end: \(report)")
    }

    @Test func r9_aWebViewHostBelievesTheCaretItsFieldTells() throws {
        let report = try Self.select("webview", .caret)
        #expect(report["pendingAfterKey"] == "false",
                "a web view host's field told its caret, and a selection read still follows the key (selectionFollows): \(report)")
        #expect(report["selectedTextReadsAfterKey"] == "0", "the selection was read by Accessibility after the key: \(report)")
        #expect(report["enhancedSets"] == "", "the trigger set AXEnhancedUserInterface in a web view host: \(report)")
        #expect(report["selection"] == "", "the draft took a selection the field didn't tell: \(report)")
    }

    @Test func r9_aWebViewHostsReadAfterTheKeySetsNoPageTreeSwitch() throws {
        let report = try Self.select("webview", .norange)
        #expect(report["pendingAfterKey"] == "true", "premise: no selection read follows a key whose field told no range: \(report)")
        #expect(report["enhancedSets"] == "" && report["enhancedReads"] == "0",
                "the selection read after the key in a web view host took the page-tree switch (AXEnhancedUserInterface): \(report)")
        #expect(report["manualSets"] == "0", "a web view host's tree was woken as an Electron app's (AXManualAccessibility): \(report)")
        #expect(report["selection"] == "hello", "the read after the key no longer takes the selection by Accessibility: \(report)")
    }

    @Test(arguments: Tells.allCases)
    func r9_aChromiumBrowserKeepsTodaysReadAfterTheKey(tells: Tells) throws {
        let report = try Self.select("chrome", tells)
        let sets = (report["enhancedSets"] ?? "").split(separator: ",")
        #expect(report["pendingAfterKey"] == "true", "Chrome: no selection read follows the key: \(report)")
        #expect(sets.first == "true" && sets.last == "false", "Chrome: the page tree isn't woken for the read, or is left on: \(report)")
        #expect(report["manualSets"] == "0", "Chrome's tree was woken as an Electron app's: \(report)")
        #expect(report["selection"] == "hello", "Chrome: the selection read after the key wasn't taken: \(report)")
    }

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

    @Test func r2_r4_aWebViewHostsWindowReadSetsTheSwitchAndLetsItGo() throws {
        let report = try WebViewApps079SelectionChild.run("front:webview")
        #expect(report["kind"] == Self.kinds["webview"], "premise: the app isn't told as a web view host: \(report["kind"] ?? "?")")
        #expect(report["front"]?.hasPrefix("not done") == false, "premise: the window's read didn't end: \(report)")
        let sets = (report["enhancedSets"] ?? "").split(separator: ",")
        #expect(sets.first == "true", "a web view host's window read didn't set AXEnhancedUserInterface: \(report)")
        #expect(sets.last == "false", "a web view host's window read left AXEnhancedUserInterface on: \(report)")
    }
}
