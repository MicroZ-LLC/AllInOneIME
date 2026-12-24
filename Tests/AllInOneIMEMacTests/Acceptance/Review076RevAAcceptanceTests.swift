import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct Review076RevAAcceptanceTests {
    static let selected = "hello wrold", wrapped = "**hello wrold**"

    static let returnMatrix: [String] = ["wechat", "chromium", "native"].flatMap { app in
        ["plain", "typeout"].flatMap { typeOut in
            ["noax", "ax"].flatMap { ax in ["selection", "caret"].map { "return:\(app):\(typeOut):\(ax):\($0)" } }
        }
    }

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

    @Test(arguments: Self.returnMatrix)
    func returnOnACommandNeverReachesTheApp(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        let app = way.components(separatedBy: ":")[1]
        if way.hasSuffix(":selection") {
            #expect(report["selectionRead"] == Self.selected, "the command wasn't written on the selection: \(report)")
        }
        Self.expectNoReturnReachedTheApp(report, app: app)
    }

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

    @Test(arguments: ["appends-native", "appends-electron"])
    func anAppThatKeepsTheSelectedTextIsLearned(_ app: String) throws {
        let report = try Review076RevAChild.run("learn:\(app)")
        #expect(report["selectionRead"] == Self.selected && report["document"] == Self.selected + Self.wrapped,
                "not a field that kept the selected text and put the result after it: \(report)")
        #expect(report["selectionOff"] == "true",
                "\(app) didn't take the result in place of the selection, but wasn't learned (`turnSelectionOff`): \(report)")
        #expect(report["againRead"] == "", "the selection is still used in \(app) after it was learned: \(report)")
    }

    @Test(arguments: ["wechat-noax", "wechat-unmoved", "wechat-reselect"])
    func weChatIsNeverLearned(_ way: String) throws {
        let report = try Review076RevAChild.run("learn:\(way)")
        let expected = way == "wechat-reselect" ? Self.wrapped : Self.selected + Self.wrapped
        #expect(report["document"] == expected, "not the path this test is for: \(report)")
        #expect(report["selectBackwards"] == (way == "wechat-noax" ? "" : "11"), "\(report)")
        #expect(report["selectionOff"] == "false", "WeChat learned as an app whose selection isn't used: \(report)")
        #expect(report["againRead"] == "see you tomorow", "the trigger on a new selection in WeChat didn't take it: \(report)")
    }

    @Test(arguments: ["native", "chromium"])
    func anAppThatReplacesTheSelectionIsNotLearned(_ app: String) throws {
        let report = try Review076RevAChild.run("learn:\(app)")
        #expect(report["document"] == Self.wrapped, "not a field that took the result in place of the selection: \(report)")
        #expect(report["selectionOff"] == "false", "learned though it replaced the selection: \(report)")
        #expect(report["againRead"] == "see you tomorow", "\(report)")
    }

    static let interruptions: [String] = ["click", "commit", "esc", "up", "letter", "focus"].flatMap { what in
        ["plain", "typeout"].map { "cancel:\(what):\($0)" }
    }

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

    @Test(arguments: ["cursor:wechat:plain", "cursor:wechat:typeout"])
    func inWeChatASnippetsCursorIsPlacedOnceTheResultIsIn(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        #expect(report["document"] == "[hello wrold]!" && report["marked"] == "", "the result didn't replace the selection: \(report)")
        #expect(report["selection"] == "{13, 0}" || report["caretMoveAskedAfterResult"] == "true",
                "the caret stayed at the end (moved before the result was in, and dropped): \(report)")
    }

    @Test(arguments: ["cursor:native:plain", "cursor:native:typeout"])
    func elsewhereASnippetsCursorIsPlacedAsBefore(_ way: String) throws {
        let report = try Review076RevAChild.run(way)
        #expect(report["document"] == "[hello wrold]!" && report["selection"] == "{13, 0}", "\(report)")
    }
}

enum Review076RevAChild {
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
