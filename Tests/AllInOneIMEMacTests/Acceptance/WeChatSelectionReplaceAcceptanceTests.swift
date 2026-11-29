import AllInOneIMETestSupport
import Foundation
import Testing

// WeChat 4.2 (`com.tencent.xinWeChat`, `FieldInfo.tellsNoField`), seen on screen: `hello wrold` selected in the message
// box, the command trigger `~`, `improve`, ⏎ ⏎, result 1 picked, ⏎. Expected: the result in place of the selected text.
// Seen: `hello wroldHello, world.`, the result at the caret. The trigger key marks the selected text in its own place and
// commits it as it was (`draftKeyMark`, `markKeyAddingNothing`: the log's "marked … in place of 11"), so WeChat's own
// selection is a caret after it; the result then goes in with `insertText(_:replacementRange:)` over the selection's
// range (`case let .replace` in `apply`), and WeChat ignores that range with nothing selected: it inserts at the caret.
// It does honour `setMarkedText(_:selectionRange:replacementRange:)`'s range (the trigger key's mark).
//
// Expected (the spec): in an app that tells no field, a result over a range whose text the field still tells as the
// selection read is marked in place of that range and committed (`insertText` with no range), so it replaces the
// selected text; where the field no longer holds the selection's text there, it goes in as today. Nothing else changes:
// another app's result still goes in with `insertText` over the range; Esc on a command on the selection leaves the text;
// WeChat isn't learned as an app whose selection isn't used (`LearnedStore.turnSelectionOff`) by such a replace.
//
// The input method's own controller, as Issue58Tests runs it: Sources/AllInOneIME compiled into a child with main.swift's
// dispatch replaced, its keys pressed through `handle(_:client:)` into a field of the child's own (`ReplaceField`:
// WeChat's message box as above, or TextEdit's NSTextView), the result from a stand-in for the on-device model (nothing
// sent anywhere). No key tap, no key posted, no Accessibility (stubbed off: nothing read of the Mac's own apps), secure
// input off, the child's home and keychain its own.

@Suite(.serialized)
struct WeChatSelectionReplaceAcceptanceTests {
    static let selected = "hello wrold", result = "Hello, world."
    static let weChat: Result<WeChatReplaceChild.Report, Error> = Result { try WeChatReplaceChild.run("wechat") }

    /// The run as seen on screen: the trigger key marked the selected text in its own place and committed it (the
    /// caret after it), the draft started on it, the model's result was picked. Then the result replaces the selected
    /// text, marked in place of its range and committed; never at the caret.
    @Test func inWeChatThePickedResultReplacesTheSelectedText() throws {
        let report = try Self.weChat.get()
        #expect(report["triggerCalls"]?.contains("mark hello wrold@{0, 11}") == true && report["afterTrigger"] == "hello wrold|{11, 0}",
                "not the run seen on screen (the trigger key's mark): \(report)")
        #expect(report["selectionRead"] == Self.selected && report["picked"] == Self.result, "\(report)")
        #expect(report["document"] == Self.result && report["marked"] == "",
                "WeChat's message box holds \"\(report["document"] ?? "?")\", not the result in place of the selection: \(report)")
        #expect(report["pickCalls"]?.contains("mark \(Self.result)@{0, 11}") == true,
                "the result wasn't marked in place of the selection's range: \(report)")
    }

    /// The same replace leaves WeChat's selection in use: not learned as an app whose field didn't take a result in
    /// place of the selection (read back after `replacementChecks`), and the trigger on a new selection takes it.
    @Test func inWeChatSuchAReplaceDoesNotTurnTheSelectionOff() throws {
        let report = try Self.weChat.get()
        #expect(report["selectionOff"] == "false", "WeChat learned as an app whose selection isn't used: \(report)")
        #expect(report["againRead"] == "see you tomorow" && report["againInPanel"] == "true",
                "the trigger on a new selection in WeChat didn't take it: \(report)")
    }

    /// WeChat's field no longer holding the selection's text at its range when the result is picked: nothing is marked
    /// over that range (it would take out text that isn't the selection); the result goes in as today.
    @Test func inWeChatAFieldNoLongerHoldingTheSelectionGetsTheResultAsToday() throws {
        let report = try WeChatReplaceChild.run("wechat-changed")
        #expect(report["picked"] == Self.result, "\(report)")
        #expect(report["pickCalls"]?.contains("mark \(Self.result)") == false, "the result was marked over other text: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{0, 11}") == true, "not today's insert over the range: \(report)")
    }

    /// Another app (TextEdit's NSTextView, which honours an insert's range): the result goes in with `insertText` over
    /// the selection's range, never marked, as today.
    @Test func anotherAppStillGetsTheResultInsertedOverTheRange() throws {
        let report = try WeChatReplaceChild.run("textedit")
        #expect(report["selectionRead"] == Self.selected && report["picked"] == Self.result, "\(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{0, 11}") == true
                && report["pickCalls"]?.contains("mark \(Self.result)") == false, "\(report)")
        #expect(report["document"] == Self.result && report["marked"] == "", "\(report)")
    }

    /// Esc on `~improve` written on WeChat's selection: the selected text as it was, nothing left marked.
    @Test func inWeChatEscLeavesTheSelectedText() throws {
        let report = try WeChatReplaceChild.run("wechat-esc")
        #expect(report["selectionRead"] == Self.selected && report["composing"] == "false", "\(report)")
        #expect(report["document"] == Self.selected && report["marked"] == "", "\(report)")
    }
}

enum WeChatReplaceChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    /// What the child told: its "KV key value" lines.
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
