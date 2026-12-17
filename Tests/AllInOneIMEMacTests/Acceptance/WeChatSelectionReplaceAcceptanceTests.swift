import AllInOneIMETestSupport
import Foundation
import Testing

// WeChat 4.2 (`com.tencent.xinWeChat`, `FieldInfo.tellsNoField`), seen on screen: `hello wrold` selected in the message
// box, the command trigger `~`, `improve`, ⏎ ⏎, result 1 picked, ⏎. Expected: the result in place of the selected text.
// Seen: `hello wroldHello, world.`, the result at the caret, before PR #213 and after it. The trigger key marks the
// selected text in its own place and commits it as it was (`draftKeyMark`, `markKeyAddingNothing`: the log's "marked …
// in place of 11"), so WeChat's own selection is a caret after it. WeChat honours a replacement range, an insert's and a
// mark's alike, only where it is what the field has selected now (the trigger key's mark was: the text was selected);
// with a caret it ignores the range and puts the text in at the caret. So PR #213's mark over the selection's range
// (`markRow` with it, "13 UTF-16 units in place of 11" in the log) went in at the caret too.
//
// Expected (the spec): in an app that tells no field, a result in place of the selection the trigger key marked
// (`selectionMarked`), where the field still holds that text in that range with the caret right after it, first has
// the field select that text again: the controller's `selectBackwards` (Shift+← posted once per character, the selected
// text's `Character` count), the field's selected range then waited for (on the main run loop, about 0.5 s at most)
// until it is that range, and the result inserted with no range (`insertText(_:replacementRange:)` with `NSNotFound`),
// which replaces what is selected. Where the field doesn't select it within the wait, the result goes in as today
// (inserted with the range: at the caret), never in place of other text. Where the field no longer holds the text
// there, nothing is selected and the result goes in as today; where the caret isn't right after it, nothing is selected
// either (the session gives the command up: `SessionText.selectionUnchanged`). A kept draft restored
// (the focus lost and back: a new field session) still replaces. Nothing else changes: another app's result still goes
// in with `insertText` over the range; Esc on a command on the selection leaves the text; WeChat isn't learned as an app
// whose selection isn't used (`LearnedStore.turnSelectionOff`) by such a replace.
//
// The input method's own controller, as Issue58Tests runs it: Sources/AllInOneIME compiled into a child with main.swift's
// dispatch replaced, its keys pressed through `handle(_:client:)` into a field of the child's own (`ReplaceField`:
// WeChat's message box as above, or TextEdit's NSTextView), the result from a stand-in for the on-device model (nothing
// sent anywhere), `selectBackwards` replaced by Shift+← the field gets a little later, one key at a time. No key tap, no
// key posted, no Accessibility (stubbed off: nothing read of the Mac's own apps), secure input off, the child's home and
// keychain its own.
//
// 0.7.8 (AI commands, spec rules 7 and 16): `@improve` runs in the conversation; the result is picked there (⇧⏎ inserts
// version 1, `Hello, world.`) and replaces the selected range as before.

@Suite(.serialized)
struct WeChatSelectionReplaceAcceptanceTests {
    static let selected = "hello wrold", result = "Hello, world."
    static let weChat: Result<WeChatReplaceChild.Report, Error> = Result { try WeChatReplaceChild.run("wechat") }

    /// The run as seen on screen: the trigger key marked the selected text in its own place and committed it (the
    /// caret after it), the draft started on it, the model's result was picked.
    static func expectTheRunSeenOnScreen(_ report: WeChatReplaceChild.Report, text: String = selected, range: String = "{0, 11}",
                                         after: String = "{11, 0}") {
        #expect(report["triggerCalls"]?.contains("mark \(text)@\(range) [selected \(range)]") == true
                && report["afterTrigger"]?.hasSuffix("|\(after)") == true,
                "not the run seen on screen (the trigger key's mark): \(report)")
        #expect(report["selectionRead"] == text && report["picked"] == Self.result, "\(report)")
    }

    /// The result replaces the selected text: the field made to select it again (Shift+← once per character), then the
    /// result inserted with no range over that selection; never at the caret.
    @Test func inWeChatThePickedResultReplacesTheSelectedText() throws {
        let report = try Self.weChat.get()
        Self.expectTheRunSeenOnScreen(report)
        #expect(report["document"] == Self.result && report["marked"] == "",
                "WeChat's message box holds \"\(report["document"] ?? "?")\", not the result in place of the selection: \(report)")
        #expect(report["selectBackwards"] == "11", "the field wasn't made to select the 11 characters again: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{NotFound} [selected {0, 11}]") == true,
                "the result wasn't inserted with no range over the selection made again: \(report)")
    }

    /// The same replace leaves WeChat's selection in use: not learned as an app whose field didn't take a result in
    /// place of the selection (read back after `replacementChecks`), and the trigger on a new selection takes it.
    @Test func inWeChatSuchAReplaceDoesNotTurnTheSelectionOff() throws {
        let report = try Self.weChat.get()
        #expect(report["selectionOff"] == "false", "WeChat learned as an app whose selection isn't used: \(report)")
        #expect(report["againRead"] == "see you tomorow" && report["againInPanel"] == "true",
                "the trigger on a new selection in WeChat didn't take it: \(report)")
    }

    /// The focus lost and back while `~improve` is written on the selection: the draft kept and shown again, in a new
    /// field session, the field as it was. The picked result still replaces the selected text.
    @Test func inWeChatAKeptDraftRestoredStillReplacesTheSelectedText() throws {
        let report = try WeChatReplaceChild.run("wechat-kept")
        Self.expectTheRunSeenOnScreen(report)
        #expect(report["keptOnLeave"] == "true" && report["restored"] == "true" && report["newFieldSession"] == "true"
                && report["afterReturn"] == "\(Self.selected)|{11, 0}", "not a kept draft restored: \(report)")
        #expect(report["document"] == Self.result && report["marked"] == "", "\(report)")
        #expect(report["selectBackwards"] == "11", "\(report)")
    }

    /// Selected text whose characters aren't one UTF-16 unit each (`你好 😀` after `Hi `: 4 characters, 5 units): the
    /// field is moved back by its characters, as Shift+← moves, and only it is replaced.
    @Test func inWeChatMultiByteSelectedTextIsSelectedAgainByItsCharacters() throws {
        let report = try WeChatReplaceChild.run("wechat-multibyte")
        Self.expectTheRunSeenOnScreen(report, text: "你好 😀", range: "{3, 5}", after: "{8, 0}")
        #expect(report["selectBackwards"] == "4", "not the selected text's 4 characters: \(report)")
        #expect(report["document"] == "Hi \(Self.result)" && report["marked"] == "", "\(report)")
    }

    /// WeChat's field no longer holding the selection's text at its range when the result is picked: nothing is
    /// selected or marked over that range (it would take out text that isn't the selection); the result goes in as
    /// today, at the caret, nothing taken out.
    @Test func inWeChatAFieldNoLongerHoldingTheSelectionGetsTheResultAsToday() throws {
        let report = try WeChatReplaceChild.run("wechat-changed")
        #expect(report["picked"] == Self.result, "\(report)")
        #expect(report["selectBackwards"] == "", "the field was made to select other text: \(report)")
        #expect(report["pickCalls"]?.contains("mark \(Self.result)") == false, "the result was marked over other text: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{0, 11}") == true, "not today's insert over the range: \(report)")
        #expect(report["document"] == "HELLO WROLD\(Self.result)" && report["marked"] == "", "\(report)")
    }

    /// The text still there but the caret no longer right after it (in the middle of it): Shift+← from there would
    /// select other text, so nothing is selected backwards; the command is given up, as the session has it for a
    /// selection changed since (`SessionText.selectionUnchanged`), and the field keeps its text.
    @Test func inWeChatACaretNoLongerAfterTheSelectionSelectsNothingAndLosesNothing() throws {
        let report = try WeChatReplaceChild.run("wechat-caret-moved")
        Self.expectTheRunSeenOnScreen(report)
        #expect(report["selectBackwards"] == "", "the field was made to select from another caret: \(report)")
        #expect(report["document"] == Self.selected && report["marked"] == "", "\(report)")
    }

    /// A field that never selects the text again (Shift+← not followed): after the wait the result goes in as today,
    /// with the range (at the caret), the selected text kept and nothing left marked.
    @Test func inWeChatAFieldThatDoesNotSelectTheTextAgainLosesNothing() throws {
        let report = try WeChatReplaceChild.run("wechat-unmoved")
        Self.expectTheRunSeenOnScreen(report)
        #expect(report["selectBackwards"] == "11", "the field wasn't asked to select the text again: \(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{0, 11}") == true, "not today's insert over the range: \(report)")
        #expect(report["document"] == "\(Self.selected)\(Self.result)" && report["marked"] == "", "\(report)")
    }

    /// Another app (TextEdit's NSTextView, which honours an insert's range): the result goes in with `insertText` over
    /// the selection's range, never marked, nothing selected backwards, as today.
    @Test func anotherAppStillGetsTheResultInsertedOverTheRange() throws {
        let report = try WeChatReplaceChild.run("textedit")
        #expect(report["selectionRead"] == Self.selected && report["picked"] == Self.result, "\(report)")
        #expect(report["pickCalls"]?.contains("insert \(Self.result)@{0, 11}") == true
                && report["pickCalls"]?.contains("mark \(Self.result)") == false, "\(report)")
        #expect(report["selectBackwards"] == "", "\(report)")
        #expect(report["document"] == Self.result && report["marked"] == "", "\(report)")
    }

    /// Esc on `~improve` written on WeChat's selection: the selected text as it was, nothing left marked, nothing
    /// selected backwards.
    @Test func inWeChatEscLeavesTheSelectedText() throws {
        let report = try WeChatReplaceChild.run("wechat-esc")
        #expect(report["selectionRead"] == Self.selected && report["composing"] == "false", "\(report)")
        #expect(report["document"] == Self.selected && report["marked"] == "", "\(report)")
        #expect(report["selectBackwards"] == "", "\(report)")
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
