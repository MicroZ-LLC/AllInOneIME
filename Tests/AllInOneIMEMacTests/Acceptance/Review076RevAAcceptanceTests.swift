import AllInOneIMETestSupport
import Foundation
import Testing

// The 0.7.6 review "revA" (items 1, 3 and 4), written from what the review, the changelog and the code's own contracts
// say should happen. The input method's own controller in a child, as WeChatReselectPathsAcceptanceTests runs it:
// Sources/AllInOneIME compiled with main.swift's dispatch replaced (Review076RevAHarness), its keys as they come on a Mac
// (with Accessibility at the key tap first, `keyAtTap`; without it, handed over by the app, `handle(_:client:)`), into a
// field of the child's own: WeChat 4.2's message box, Slack's (a Chromium app's), TextEdit's, or an app's that puts a
// result in after the selection rather than in its place. The commands are snippets, or `~improve` from a stand-in for
// the on-device model: nothing sent anywhere. No key tap made, no key posted, no Accessibility of the Mac's own (the
// child says itself whether keys posted reach its field: `selectBackwards` moves it), secure input off.
//
// 1. The ⏎ the candidate panel takes never reaches the app. A Chromium app's page (Slack's, WeChat's) acts on a key the
//    input method took unless something is marked during it, or text of two UTF-16 units or more goes in during it
//    (`InputController.apply`, `markRow`); WeChat sends the message on such a ⏎. A key taken at the key tap no app has.
//    A Mac app's field (TextEdit's) never acts on a key the input method took.
// 3. An app whose field doesn't take a command's result in place of the selection (the selected text still there, the
//    result not in its place) is learned (`LearnedStore.turnSelectionOff`) and its selection isn't used there again
//    (CHANGELOG: "Selection not used in …"); never WeChat (`FieldInfo.tellsNoField`), whose result after the selection
//    comes of the input method's own path (no Accessibility, or the field not selecting it again).
// 4. In WeChat, a result waiting for the field to select the text again (`replaceRange`: Shift+← posted, the field
//    polled) is given up on a click in the field, Esc, another key or the focus moving: nothing put in or typed out, the
//    text kept. A snippet's `{cursor}` there puts the caret in place once the result is in.

@Suite(.serialized)
struct Review076RevAAcceptanceTests {
    static let selected = "hello wrold", wrapped = "**hello wrold**"

    // MARK: 1. ⏎ never reaches the app

    /// Every app kind × Type Out × Accessibility × a selection or a caret.
    static let returnMatrix: [String] = ["wechat", "chromium", "native"].flatMap { app in
        ["plain", "typeout"].flatMap { typeOut in
            ["noax", "ax"].flatMap { ax in ["selection", "caret"].map { "return:\(app):\(typeOut):\(ax):\($0)" } }
        }
    }

    /// Every ⏎ in `report` kept from the app: taken at the key tap; or taken as the app handed it over, with (but in a
    /// Mac app's field, `native`, or a ⏎ `nothingToMark` excuses) text marked or inserted during it, not an empty mark or
    /// an empty insert alone.
    static func expectNoReturnReachedTheApp(_ report: Review076RevAChild.Report, app: String,
                                            nothingToMark: (Int) -> Bool = { _ in false }) {
        let returns = (report["returns"] ?? "").components(separatedBy: ",").filter { !$0.isEmpty }
        #expect(!returns.isEmpty, "no ⏎ answered: \(report)")
        let reached = returns.indices.filter { index in
            let answer = returns[index]
            if answer.hasPrefix("tap ") { return false }
            guard answer.hasPrefix("taken ") else { return true }
            return app != "native" && answer == "taken nothing" && !nothingToMark(index)
        }
        let calls = (report["returnCalls"] ?? "").components(separatedBy: " ¦ ")
        #expect(reached.isEmpty,
                "a ⏎ reached the app (WeChat or the page would send the message on it): \(reached.map { "\(returns[$0]) [during it: \(calls.indices.contains($0) ? calls[$0] : "?")]" }): \(report)")
    }

    /// `~bold` ⏎ on the selection (or `~mysig` ⏎ at a caret).
    @Test(arguments: Self.returnMatrix)
    func returnOnACommandNeverReachesTheApp(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        let app = way.components(separatedBy: ":")[1]
        if way.hasSuffix(":selection") {
            #expect(report["selectionRead"] == Self.selected, "the command wasn't written on the selection: \(report)")
        }
        Self.expectNoReturnReachedTheApp(report, app: app)
    }

    /// `~improve` ⏎ on the selection, its first version picked with ⏎: no ⏎ of the three reaches WeChat or the page.
    /// Out of scope (the owner, 2026-11-28): in Slack's page without Accessibility, a ⏎ that runs `~improve` (before the
    /// pick, `returnsBeforePick`) with nothing marked during it, as there is nothing to mark yet (`draftKeyMark`: a key
    /// that reaches the page rather than text lost). The ⏎ that picks the result is held to it everywhere.
    @Test(arguments: ["wechat", "chromium"].flatMap { app in
        ["plain:noax", "typeout:noax", "plain:ax", "typeout:ax"].map { "improve:\(app):\($0)" }
    })
    func returnOnAnAIResultNeverReachesTheApp(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        #expect(report["selectionRead"] == Self.selected && report["choosing"] == "true", "no result to pick: \(report)")
        let app = way.components(separatedBy: ":")[1]
        let running = app == "chromium" && way.hasSuffix(":noax") ? Int(report["returnsBeforePick"] ?? "") ?? 0 : 0
        Self.expectNoReturnReachedTheApp(report, app: app, nothingToMark: { $0 < running })
    }

    // MARK: 3. Learning an app whose field doesn't take the result in the selection's place

    /// A Mac app's field and an Electron app's that put the result in after the selected text, keeping it: learned, and
    /// the trigger on a new selection there no longer takes it.
    @Test(arguments: ["appends-native", "appends-electron"])
    func anAppThatKeepsTheSelectedTextIsLearned(_ app: String) throws {
        let report = try Review076RevAChild.run("learn:\(app)")
        #expect(report["selectionRead"] == Self.selected && report["document"] == Self.selected + Self.wrapped,
                "not a field that kept the selected text and put the result after it: \(report)")
        #expect(report["selectionOff"] == "true",
                "\(app) didn't take the result in place of the selection, but wasn't learned (`turnSelectionOff`): \(report)")
        #expect(report["againRead"] == "", "the selection is still used in \(app) after it was learned: \(report)")
    }

    /// WeChat never learned: the result after the selected text without Accessibility (by design), where the field
    /// never selects the text again (`selectBackwards` not followed), and where it does (the result in its place).
    @Test(arguments: ["wechat-noax", "wechat-unmoved", "wechat-reselect"])
    func weChatIsNeverLearned(_ way: String) throws {
        let report = try Review076RevAChild.run("learn:\(way)")
        let expected = way == "wechat-reselect" ? Self.wrapped : Self.selected + Self.wrapped
        #expect(report["document"] == expected, "not the path this test is for: \(report)")
        #expect(report["selectBackwards"] == (way == "wechat-noax" ? "" : "11"), "\(report)")
        #expect(report["selectionOff"] == "false", "WeChat learned as an app whose selection isn't used: \(report)")
        #expect(report["againRead"] == "see you tomorow", "the trigger on a new selection in WeChat didn't take it: \(report)")
    }

    /// Fields that take the result in place of the selection (TextEdit's, Slack's): not learned.
    @Test(arguments: ["native", "chromium"])
    func anAppThatReplacesTheSelectionIsNotLearned(_ app: String) throws {
        let report = try Review076RevAChild.run("learn:\(app)")
        #expect(report["document"] == Self.wrapped, "not a field that took the result in place of the selection: \(report)")
        #expect(report["selectionOff"] == "false", "learned though it replaced the selection: \(report)")
        #expect(report["againRead"] == "see you tomorow", "\(report)")
    }

    // MARK: 4. WeChat's reselect given up; a snippet's caret after it

    /// Each interruption while the result waits for WeChat's field to select the text again, Type Out off and on.
    static let interruptions: [String] = ["click", "commit", "esc", "up", "letter", "focus"].flatMap { what in
        ["plain", "typeout"].map { "cancel:\(what):\($0)" }
    }

    /// A click in the field (the mouse down the input method is told of; IMK's `commitComposition`), Esc, ↑, a letter,
    /// or the focus leaving (`deactivateServer`), before the field followed the Shift+← keys: the result never goes in
    /// or is typed out, the text stays (with the letter typed after it).
    @Test(arguments: Self.interruptions)
    func inWeChatAPendingReselectIsGivenUp(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        #expect(report["selectionRead"] == Self.selected && report["selectBackwards"] == "11"
                && report["beforeInterrupt"]?.hasPrefix("\(Self.selected)|") == true,
                "not a result waiting for the field to select the text again: \(report)")
        let expected = way.hasPrefix("cancel:letter:") ? Self.selected + "a" : Self.selected
        #expect(report["document"] == expected && report["marked"] == "" && report["typingOut"] == "false",
                "the result went in (or was typed out) after the interruption: \"\(report["document"] ?? "?")\", calls since: \(report["afterInterrupt"] ?? ""): \(report)")
    }

    /// `~wrapc` (`[{selection}]{cursor}!`) ⏎ on WeChat's selection, Type Out off and on: once the result is in, the
    /// caret before the "!" (UTF-16 13: a ← posted moves the child's field as it moves WeChat's), or at least asked to go
    /// there after the result went in (an empty mark at it, which WeChat's field, taking a range only where it is what is
    /// selected, doesn't follow).
    @Test(arguments: ["cursor:wechat:plain", "cursor:wechat:typeout"])
    func inWeChatASnippetsCursorIsPlacedOnceTheResultIsIn(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        #expect(report["document"] == "[hello wrold]!" && report["marked"] == "", "the result didn't replace the selection: \(report)")
        #expect(report["selection"] == "{13, 0}" || report["caretMoveAskedAfterResult"] == "true",
                "the caret stayed at the end (moved before the result was in, and dropped): \(report)")
    }

    /// The same in TextEdit, where the result goes in during the key: the caret before the "!" (the check above holds).
    @Test(arguments: ["cursor:native:plain", "cursor:native:typeout"])
    func elsewhereASnippetsCursorIsPlacedAsBefore(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        #expect(report["document"] == "[hello wrold]!" && report["selection"] == "{13, 0}", "\(report)")
    }
}

enum Review076RevAChild {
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
        let home = TestScratch.temporary("review076-reva-home-\(UUID().uuidString)", isDirectory: true)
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
        let scratch = TestScratch.temporary("review076-reva-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + Review076RevAHarness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let stubs = scratch.appendingPathComponent("Stubs.c"), stubsObject = scratch.appendingPathComponent("Stubs.o")
        try Review076RevAHarness.stubs.write(to: stubs, atomically: true, encoding: .utf8)
        let clang = Process()
        clang.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        clang.arguments = ["clang", "-c", stubs.path, "-o", stubsObject.path]
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else { throw Failure(description: "compiling the C stubs failed") }
        let executable = scratch.appendingPathComponent("review076-reva")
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
