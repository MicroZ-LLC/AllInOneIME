import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct WeChatSelectionReplaceAcceptanceTests {
    static let selected = "hello wrold", result = "Hello, world."
    static let weChat: Result<WeChatReplaceChild.Report, Error> = Result { try WeChatReplaceChild.run("wechat") }

    static func expectTheRunSeenOnScreen(_ report: WeChatReplaceChild.Report, text: String = selected, range: String = "{0, 11}",
                                         after: String = "{11, 0}") {
        #expect(report["triggerCalls"]?.contains("mark \(text)@\(range) [selected \(range)]") == true
                && report["afterTrigger"]?.hasSuffix("|\(after)") == true,
                "not the run seen on screen (the trigger key's mark): \(report)")
        #expect(report["selectionRead"] == text && report["picked"] == Self.result, "\(report)")
    }

    @Test func inWeChatThePickedResultReplacesTheSelectedText() throws {
        let report = try Self.weChat.get()
        Self.expectTheRunSeenOnScreen(report)
        #expect(report["document"] == Self.result && report["marked"] == "",
                "WeChat's message box holds \"\(report["document"] ?? "?")\", not the result in place of the selection: \(report)")
        #expect(report["selectBackwards"] == "11", "the field wasn't made to select the 11 characters again: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{NotFound} [selected {0, 11}]") == true,
                "the result wasn't inserted with no range over the selection made again: \(report)")
    }

    @Test func inWeChatSuchAReplaceDoesNotTurnTheSelectionOff() throws {
        let report = try Self.weChat.get()
        #expect(report["selectionOff"] == "false", "WeChat learned as an app whose selection isn't used: \(report)")
        #expect(report["againRead"] == "see you tomorow" && report["againInPanel"] == "true",
                "the trigger on a new selection in WeChat didn't take it: \(report)")
    }

    @Test func inWeChatAKeptDraftRestoredStillReplacesTheSelectedText() throws {
        let report = try WeChatReplaceChild.run("wechat-kept")
        Self.expectTheRunSeenOnScreen(report)
        #expect(report["keptOnLeave"] == "true" && report["restored"] == "true" && report["newFieldSession"] == "true"
                && report["afterReturn"] == "\(Self.selected)|{11, 0}", "not a kept draft restored: \(report)")
        #expect(report["document"] == Self.result && report["marked"] == "", "\(report)")
        #expect(report["selectBackwards"] == "11", "\(report)")
    }

    @Test func inWeChatMultiByteSelectedTextIsSelectedAgainByItsCharacters() throws {
        let report = try WeChatReplaceChild.run("wechat-multibyte")
        Self.expectTheRunSeenOnScreen(report, text: "你好 😀", range: "{3, 5}", after: "{8, 0}")
        #expect(report["selectBackwards"] == "4", "not the selected text's 4 characters: \(report)")
        #expect(report["document"] == "Hi \(Self.result)" && report["marked"] == "", "\(report)")
    }

    @Test func inWeChatAFieldNoLongerHoldingTheSelectionGetsTheResultAsToday() throws {
        let report = try WeChatReplaceChild.run("wechat-changed")
        #expect(report["picked"] == Self.result, "\(report)")
        #expect(report["selectBackwards"] == "", "the field was made to select other text: \(report)")
        #expect(report["pickCalls"]?.contains("mark \(Self.result)") == false, "the result was marked over other text: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{0, 11}") == true, "not today's insert over the range: \(report)")
        #expect(report["document"] == "HELLO WROLD\(Self.result)" && report["marked"] == "", "\(report)")
    }

    @Test func inWeChatACaretNoLongerAfterTheSelectionSelectsNothingAndLosesNothing() throws {
        let report = try WeChatReplaceChild.run("wechat-caret-moved")
        Self.expectTheRunSeenOnScreen(report)
        #expect(report["selectBackwards"] == "", "the field was made to select from another caret: \(report)")
        #expect(report["document"] == Self.selected && report["marked"] == "", "\(report)")
    }

    @Test func inWeChatAFieldThatDoesNotSelectTheTextAgainLosesNothing() throws {
        let report = try WeChatReplaceChild.run("wechat-unmoved")
        Self.expectTheRunSeenOnScreen(report)
        #expect(report["selectBackwards"] == "11", "the field wasn't asked to select the text again: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{0, 11}") == true, "not today's insert over the range: \(report)")
        #expect(report["document"] == "\(Self.selected)\(Self.result)" && report["marked"] == "", "\(report)")
    }

    @Test func anotherAppStillGetsTheResultInsertedOverTheRange() throws {
        let report = try WeChatReplaceChild.run("textedit")
        #expect(report["selectionRead"] == Self.selected && report["picked"] == Self.result, "\(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{0, 11}") == true
                && report["pickCalls"]?.contains("mark \(Self.result)") == false, "\(report)")
        #expect(report["selectBackwards"] == "", "\(report)")
        #expect(report["document"] == Self.result && report["marked"] == "", "\(report)")
    }

    @Test func inWeChatEscLeavesTheSelectedText() throws {
        let report = try WeChatReplaceChild.run("wechat-esc")
        #expect(report["selectionRead"] == Self.selected && report["composing"] == "false", "\(report)")
        #expect(report["document"] == Self.selected && report["marked"] == "", "\(report)")
        #expect(report["selectBackwards"] == "", "\(report)")
    }
}

enum WeChatReplaceChild {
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
        let home = TestScratch.temporary("wechat-replace-home-\(UUID().uuidString)", isDirectory: true)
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
        let scratch = TestScratch.temporary("wechat-replace-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + WeChatReplaceHarness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let stubs = scratch.appendingPathComponent("Stubs.c"), stubsObject = scratch.appendingPathComponent("Stubs.o")
        try WeChatReplaceHarness.stubs.write(to: stubs, atomically: true, encoding: .utf8)
        let clang = Process()
        clang.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        clang.arguments = ["clang", "-c", stubs.path, "-o", stubsObject.path]
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else { throw Failure(description: "compiling the C stubs failed") }
        let executable = scratch.appendingPathComponent("wechat-replace")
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
