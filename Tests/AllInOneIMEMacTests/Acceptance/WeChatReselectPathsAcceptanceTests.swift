import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct WeChatReselectPathsAcceptanceTests {
    static let selected = "hello wrold", wrapped = "**hello wrold**", clipboard = "Hello, world."

    static func expectTheTriggerSeenOnScreen(_ report: WeChatReselectChild.Report) {
        #expect(report["triggerCalls"]?.contains("mark \(selected)@{0, 11} [selected {0, 11}]") == true
                && report["afterTrigger"] == "\(selected)|{11, 0}" && report["selectionRead"] == selected,
                "not the trigger seen on screen: \(report)")
    }

    static func calls(_ report: WeChatReselectChild.Report) -> [String] {
        (report["pickCalls"] ?? "").components(separatedBy: " | ").filter { !$0.isEmpty }
    }

    @Test func inWeChatAClickOnASnippetsRowReplacesTheSelectedText() throws {
        let report = try WeChatReselectChild.run("wechat-click")
        Self.expectTheTriggerSeenOnScreen(report)
        #expect(report["clickable"] == "true", "the panel's rows weren't the controller's to click: \(report)")
        #expect(report["document"] == Self.wrapped && report["marked"] == "",
                "WeChat's message box holds \"\(report["document"] ?? "?")\", not the result in place of the selection: \(report)")
        #expect(report["selectBackwards"] == "11", "the field wasn't made to select the 11 characters again: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.wrapped)@{NotFound} [selected {0, 11}]") == true,
                "the result wasn't inserted over the selection made again: \(report)")
    }

    @Test func inWeChatAClickOnAnAIResultReplacesTheSelectedText() throws {
        let report = try WeChatReselectChild.run("wechat-click-ai")
        Self.expectTheTriggerSeenOnScreen(report)
        #expect(report["choosing"] == "true" && report["clickedRowShown"] == Self.clipboard && report["clickable"] == "true",
                "no result row to click: \(report)")
        #expect(report["document"] == Self.clipboard && report["marked"] == "",
                "WeChat's message box holds \"\(report["document"] ?? "?")\", not the result in place of the selection: \(report)")
        #expect(report["selectBackwards"] == "11", "the field wasn't made to select the 11 characters again: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.clipboard)@{NotFound} [selected {0, 11}]") == true, "\(report)")
    }

    static func expectTypedOnlyAfterTheSelectionIsBack(_ report: WeChatReselectChild.Report) {
        #expect(report["selectBackwards"] == "11", "the field wasn't made to select the text again: \(report)")
        let calls = Self.calls(report)
        let typed = calls.indices.filter { index in
            let call = calls[index]
            return call.hasPrefix("insert ") && !call.hasPrefix("insert @")
        }
        let restored = calls.firstIndex { $0.hasPrefix("insert ") && $0.hasSuffix("[selected {0, 11}]") }
        #expect(restored != nil, "nothing went in over the selection made again: \(report)")
        if let restored, let first = typed.first {
            #expect(first >= restored, "typing started before the selection was made again: \(calls)")
        }
        let overOther = typed.filter { !calls[$0].hasSuffix("[selected {0, 11}]") && !calls[$0].contains(", 0}]") }
        #expect(overOther.isEmpty, "typed while the field selected other text: \(overOther.map { calls[$0] })")
        #expect(report["document"] == Self.wrapped && report["marked"] == "",
                "not the result alone (left over, doubled or mixed): \"\(report["document"] ?? "?")\": \(report)")
    }

    @Test func inWeChatAResultTypedOutAfterAClickIsTypedOnlyOnceTheSelectionIsBack() throws {
        let report = try WeChatReselectChild.run("wechat-click-typeout")
        Self.expectTheTriggerSeenOnScreen(report)
        Self.expectTypedOnlyAfterTheSelectionIsBack(report)
    }

    @Test func inWeChatAResultTypedOutAfterReturnIsTypedOnlyOnceTheSelectionIsBack() throws {
        let report = try WeChatReselectChild.run("wechat-return-typeout")
        Self.expectTheTriggerSeenOnScreen(report)
        Self.expectTypedOnlyAfterTheSelectionIsBack(report)
    }

    static func expectNoReturnReachedWeChat(_ report: WeChatReselectChild.Report) {
        let returns = (report["returns"] ?? "").components(separatedBy: ",")
        #expect(!returns.isEmpty && returns.allSatisfy { $0 == "taken marked" || $0 == "taken inserted" },
                "a ⏎ reached WeChat (it would send the message): \(returns): \(report)")
    }

    @Test func withoutAccessibilityInWeChatReturnKeepsTheSelectedTextAndNeverReachesWeChat() throws {
        let report = try WeChatReselectChild.run("wechat-noax-return")
        Self.expectTheTriggerSeenOnScreen(report)
        #expect(report["selectBackwards"] == "", "Shift+← asked for where keys can't be posted (not the fallback): \(report)")
        #expect(report["document"] == Self.selected + Self.wrapped && report["marked"] == "",
                "the selected text lost, or other text taken out: \"\(report["document"] ?? "?")\": \(report)")
        Self.expectNoReturnReachedWeChat(report)
    }

    @Test func withoutAccessibilityAnElectronNamedAppKeepsReturnFromTheAppWhileItsProbeIsPending() throws {
        let report = try WeChatReselectChild.run("electron-named-noax-return")
        Self.expectNoReturnReachedWeChat(report)
        #expect(report["document"] == Self.selected + Self.wrapped && report["marked"] == "",
                "the selected text lost, or other text taken out: \"\(report["document"] ?? "?")\": \(report)")
    }

    @Test func withoutAccessibilityInWeChatAClickKeepsTheSelectedText() throws {
        let report = try WeChatReselectChild.run("wechat-noax-click")
        Self.expectTheTriggerSeenOnScreen(report)
        #expect(report["selectBackwards"] == "", "Shift+← asked for where keys can't be posted (not the fallback): \(report)")
        #expect(report["document"] == Self.selected + Self.wrapped && report["marked"] == "",
                "the selected text lost, or other text taken out: \"\(report["document"] ?? "?")\": \(report)")
    }

    @Test func withoutAccessibilityInWeChatAResultAfterTheKeyKeepsTheSelectedText() throws {
        let report = try WeChatReselectChild.run("wechat-async-noax")
        Self.expectTheTriggerSeenOnScreen(report)
        #expect(report["selectBackwards"] == "", "Shift+← asked for where keys can't be posted (not the fallback): \(report)")
        #expect(report["document"] == Self.selected + Self.clipboard && report["marked"] == "",
                "the selected text lost, or other text taken out: \"\(report["document"] ?? "?")\": \(report)")
        Self.expectNoReturnReachedWeChat(report)
    }

    @Test func inWeChatAResultThatComesAfterTheKeyStillReplacesTheSelectedText() throws {
        let report = try WeChatReselectChild.run("wechat-async")
        Self.expectTheTriggerSeenOnScreen(report)
        #expect(report["callsDuringKey"]?.contains("insert \(Self.clipboard)") == false,
                "the result went in during the key, not after it (not the path this test is for): \(report)")
        #expect(report["document"] == Self.clipboard && report["marked"] == "",
                "WeChat's message box holds \"\(report["document"] ?? "?")\", not the result in place of the selection: \(report)")
        #expect(report["selectBackwards"] == "11", "the field wasn't made to select the 11 characters again: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.clipboard)@{NotFound} [selected {0, 11}]") == true, "\(report)")
    }

    @Test func inWeChatWithNothingSelectedTheResultGoesInAtTheCaret() throws {
        let report = try WeChatReselectChild.run("wechat-caret")
        #expect(report["selectionRead"] == "", "\(report)")
        #expect(report["document"] == "hi\nBest wishesthere" && report["marked"] == "", "\(report)")
        #expect(report["selectBackwards"] == "", "\(report)")
        Self.expectNoReturnReachedWeChat(report)
    }

    @Test func inWeChatWithNothingSelectedEscLeavesNothing() throws {
        let report = try WeChatReselectChild.run("wechat-caret-esc")
        #expect(report["composing"] == "false" && report["document"] == "hi\nthere" && report["marked"] == "", "\(report)")
        #expect(report["selectBackwards"] == "", "\(report)")
    }

    @Test(arguments: ["slack-return", "slack-click", "textedit-return", "textedit-click"])
    func elsewhereTheResultIsStillInsertedOverTheRange(_ way: String) throws {
        let report = try WeChatReselectChild.run(way)
        #expect(report["selectionRead"] == Self.selected, "\(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.wrapped)@{0, 11}") == true
                && report["pickCalls"]?.contains("mark \(Self.wrapped)") == false, "\(report)")
        #expect(report["selectBackwards"] == "", "\(report)")
        #expect(report["document"] == Self.wrapped && report["marked"] == "", "\(report)")
    }

    @Test func inSlackWithNothingSelectedTheResultGoesInAtTheCaret() throws {
        let report = try WeChatReselectChild.run("slack-caret")
        #expect(report["document"] == "hi\nBest wishesthere" && report["marked"] == "", "\(report)")
        #expect(report["selectBackwards"] == "", "\(report)")
    }

    @Test func inTextEditAResultTypedOutStillReplacesTheSelection() throws {
        let report = try WeChatReselectChild.run("textedit-typeout")
        #expect(report["pickCalls"]?.contains("insert @{0, 11}") == true, "the selection wasn't taken out over its range: \(report)")
        #expect(report["selectBackwards"] == "", "\(report)")
        #expect(report["document"] == Self.wrapped && report["marked"] == "", "\(report)")
    }
}

enum WeChatReselectChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    struct Report: CustomStringConvertible {
        var values: [String: String]
        subscript(key: String) -> String? { values[key] }
        var description: String { values.keys.sorted().map { "\($0)=\(values[$0] ?? "")" }.joined(separator: "; ") }
    }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ way: String) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = TestScratch.temporary("wechat-reselect-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home.appendingPathComponent(".config/allinoneime"), withIntermediateDirectories: true)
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
        guard status == 0 else { throw Failure(description: "the child (\(way)) failed (\(status)):\n\(output())") }
        var values: [String: String] = [:]
        for line in output().split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count == 3, fields[0] == "KV", let decoded = Data(base64Encoded: fields[2]) else { continue }
            values[fields[1]] = String(decoding: decoded, as: UTF8.self)
        }
        guard !values.isEmpty else { throw Failure(description: "the child (\(way)) told nothing:\n\(output())") }
        return Report(values: values)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("wechat-reselect-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + WeChatReselectHarness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let stubs = scratch.appendingPathComponent("Stubs.c"), stubsObject = scratch.appendingPathComponent("Stubs.o")
        try WeChatReselectHarness.stubs.write(to: stubs, atomically: true, encoding: .utf8)
        let clang = Process()
        clang.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        clang.arguments = ["clang", "-c", stubs.path, "-o", stubsObject.path]
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else { throw Failure(description: "compiling the C stubs failed") }
        let executable = scratch.appendingPathComponent("wechat-reselect")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               extraObjects: [stubsObject.path], executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n"
                          + (errors.isEmpty ? swift.output : errors.joined(separator: "\n")))
        }
        return executable
    }
}
