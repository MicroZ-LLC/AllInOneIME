import AllInOneIMECore
import Foundation
import Testing

// 0.7.7, spec "Text Replacements, round 2", item 3: "NSSpellChecker is created only when the Text Replacements switch is
// on, lazily on the first composition that needs it. Switching the switch on later works without restart. With the
// switch off, no NSSpellChecker is ever created." Independent acceptance tests, written from the spec by an author other
// than the implementation's (whose changes don't edit them).
//
// Seen as AppKit tells it: `NSSpellChecker.sharedSpellCheckerExists`, whether the process's spell checker has been made.
// The input method's sources (an executable target, which can't be imported) are compiled into a child, as
// Settings120MacTests does it, with main.swift's dispatch replaced: the child starts as the input method does what these
// rules are about (its launch warm-up, `LaunchWarmUp.run()`), then types into a text field through a session with the
// Mac's services (`SessionServices.mac`, the Mac's Text Replacements read as the app reads them), level one a stand-in
// for librime (letters compose, nothing else of the app's needed), and prints whether the spell checker exists at each
// step, and how many times the session asked for the Mac's list. Each scenario runs in a process of its own (the spell
// checker is the process's). The child's home is a folder of the test's: its config is the test's, never the user's;
// no Text Replacement of the user's is printed (only how many times the list was read).
// Not seen here: the Settings window's switch itself (it writes `textReplacements` to the config file, which the child
// writes in its place), and the time the first read takes.

@Suite(.serialized)
struct TextReplacementsSpellCheckerMacTests {
    /// Off: not at launch, not as letters are typed, not after the launch's work settles.
    @Test func withTheSwitchOffNoSpellCheckerIsEverMade() throws {
        let report = try SpellCheckerChild.run("off")
        #expect(report.value("SPELL", "start") == "0", "made before the test began: \(report)")
        #expect(report.value("COMPOSING", "typed") == "1", "the session composed nothing: \(report)")
        #expect(report.value("READS", "typed") == "0", "the list was asked for with the switch off: \(report)")
        for step in ["launch", "settled", "typed", "end"] {
            #expect(report.value("SPELL", step) == "0", "with the switch off, a spell checker was made by \(step): \(report)")
        }
    }

    /// On: not at launch; made by the first composition, which reads the list.
    @Test func withTheSwitchOnItIsMadeByTheFirstCompositionNotAtLaunch() throws {
        let report = try SpellCheckerChild.run("on")
        #expect(report.value("SPELL", "start") == "0", "made before the test began: \(report)")
        #expect(report.value("SPELL", "launch") == "0", "made at launch, not by the first composition: \(report)")
        #expect(report.value("SPELL", "settled") == "0", "made after launch, before any composition: \(report)")
        #expect(report.value("COMPOSING", "typed") == "1", "the session composed nothing: \(report)")
        #expect(report.value("READS", "typed") == "1", "the list wasn't read once by the composition: \(report)")
        #expect(report.value("SPELL", "typed") == "1", "the first composition didn't read the Mac's list: \(report)")
    }

    /// Off at launch and while typing, turned on in the config file with no restart: the next composition makes it and
    /// reads the list; turning it on alone makes none.
    @Test func turnedOnLaterTheNextCompositionMakesItWithNoRestart() throws {
        let report = try SpellCheckerChild.run("later")
        for step in ["launch", "settled", "typed"] {
            #expect(report.value("SPELL", step) == "0", "with the switch off, a spell checker was made by \(step): \(report)")
        }
        #expect(report.value("READS", "typed") == "0", "\(report)")
        #expect(report.value("SPELL", "switched") == "0", "made as the switch turned on, before a composition: \(report)")
        #expect(report.value("COMPOSING", "typedOn") == "1", "the session composed nothing: \(report)")
        #expect(report.value("READS", "typedOn") == "1", "the composition after it turned on didn't read the list: \(report)")
        #expect(report.value("SPELL", "typedOn") == "1", "turned on with no restart, the next composition made none: \(report)")
    }
}

enum SpellCheckerChild {
    /// What the child printed: each line a tag, its keys and a value, tab-separated.
    struct Report: CustomStringConvertible {
        var values: [String: String]
        var status: Int32
        var output: String
        func value(_ tag: String, _ keys: String...) -> String? { values[([tag] + keys).joined(separator: "\t")] }
        var description: String { "(the child exited \(status)):\n\(output)" }
    }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    /// The child run with `scenario` ("off", "on", "later") in a home of its own, what it printed read back.
    static func run(_ scenario: String) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("spellchecker-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let result = try command(executable, [scenario], environment: ["CFFIXED_USER_HOME": home.path, "HOME": home.path],
                                 timeout: 120)
        var values: [String: String] = [:]
        for line in result.output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count >= 2, let tag = fields.first, tag == tag.uppercased(), tag != "FAIL" else { continue }
            values[fields.dropLast().joined(separator: "\t")] = fields.last
        }
        if result.status != 0 { throw Failure(description: "the child failed (\(result.status)):\n\(result.output)") }
        return Report(values: values, status: result.status, output: result.output)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("spellchecker-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        // main.swift as written up to its dispatch, then the harness.
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + SpellCheckerHarness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("spellchecker")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }

    private static func command(_ executable: URL, _ arguments: [String], environment: [String: String] = [:],
                                timeout: TimeInterval) throws -> (status: Int32, output: String) {
        // A file, not a pipe: a long output never blocks the child.
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("spellchecker-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "timed out: \(executable.lastPathComponent) \(arguments.first ?? "")\n"
                          + ((try? String(contentsOf: log, encoding: .utf8)) ?? ""))
        }
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }
}

/// What follows main.swift's `let arguments = …` in the child: one argument, the scenario ("off": the switch off; "on":
/// on; "later": off, then turned on in the config file). It prints lines of a tag, a step and a value (tab-separated):
/// SPELL (whether `NSSpellChecker.sharedSpellCheckerExists`: 1 or 0), COMPOSING (whether the session was composing the
/// letters typed), READS (how many times the session asked for the Mac's list).
private enum SpellCheckerHarness {
    static let swift = #"""

// MARK: - TextReplacementsSpellCheckerMacTests' child (in place of main.swift's dispatch)

/// librime as far as the session needs it here: letters compose (the letters as typed their one candidate), Space puts
/// it in, Escape drops it.
final class SpellCheckerLetters: PinyinEngine {
    private var input = ""
    private var pending: String?
    var language: Language { .chinese }
    func selectSchema(_ id: String) -> Bool { true }
    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        if mask & RimeKey.releaseMask != 0 { return false }
        switch keycode {
        case 0x61...0x7A:
            input.append(Character(Unicode.Scalar(UInt8(keycode))))
            return true
        case RimeKey.space where !input.isEmpty:
            pending = input
            input = ""
            return true
        case RimeKey.escape where !input.isEmpty:
            input = ""
            return true
        default:
            return !input.isEmpty
        }
    }
    func takeCommit() -> String? {
        defer { pending = nil }
        return pending
    }
    func snapshot() -> EngineSnapshot {
        EngineSnapshot(isComposing: !input.isEmpty, preedit: input, cursor: input.count,
                       candidates: input.isEmpty ? [] : [EngineCandidate(label: "1", text: input)], highlighted: 0,
                       isAsciiMode: false)
    }
    func selectCandidate(onPage index: Int) -> Bool { false }
    func deleteCandidate(onPage index: Int) -> Bool { false }
    func setRemovedCandidates(_ texts: [String]) {}
    func commitComposition() -> String? {
        defer { input = "" }
        return input.isEmpty ? nil : input
    }
    var rawInput: String { input }
    func clearComposition() { input = "" }
    func setAsciiMode(_ on: Bool) {}
}

MainActor.assumeIsolated {
    // Never the user's config: the test's home.
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    guard let scenario = arguments.first, ["off", "on", "later"].contains(scenario) else {
        print("FAIL usage: off | on | later")
        exit(2)
    }
    func spell(_ step: String) {
        print("SPELL\t\(step)\t\(NSSpellChecker.sharedSpellCheckerExists ? 1 : 0)")
        fflush(stdout)
    }
    /// The config file as Settings writes it: Chinese and English, the switch as asked. Its date moved on, so the input
    /// method reads it anew (it re-reads a file whose date changed).
    var written = 0
    func writeConfig(on: Bool) {
        let url = Config.defaultURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let json = "{\"inputLanguages\":[\"zh\",\"en\"],\"defaultInput\":\"zh\",\"uiLanguage\":\"en\",\"textReplacements\":"
            + (on ? "true" : "false") + "}"
        do {
            try Data(json.utf8).write(to: url)
            written += 1
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(Double(written) * 10)],
                                                  ofItemAtPath: url.path)
        } catch {
            print("FAIL writing the config: \(error)")
            exit(3)
        }
    }
    func settle(_ seconds: Double) {
        let until = Date().addingTimeInterval(seconds)
        while Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    }

    spell("start")
    writeConfig(on: scenario == "on")
    _ = NSApplication.shared
    // The input method's launch: what it makes ready for the first key.
    LaunchWarmUp.run()
    spell("launch")
    settle(1.5)
    spell("settled")

    // A text field typed in: the Mac's services, level one the stand-in; the Mac's list asked for as the app asks.
    var services = SessionServices.mac
    let engine = SpellCheckerLetters()
    services.levelOne = { .engine(engine) }
    var reads = 0
    let read = services.textReplacements
    services.textReplacements = {
        reads += 1
        return read()
    }
    let session = InputSession(composer: Composer(), services: services, deliver: { _ in })
    _ = session.handle(.focus(FieldInfo(app: "com.example.editor", terminal: false)))
    func type(_ step: String) {
        let before = reads
        var composing = false
        for character in "xyz" {
            _ = session.handle(.key(KeyEvent(keyCode: 0, characters: String(character)), FieldContext()))
            composing = composing || !engine.rawInput.isEmpty
        }
        print("COMPOSING\t\(step)\t\(composing ? 1 : 0)")
        print("READS\t\(step)\t\(reads - before)")
        _ = session.handle(.key(KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}"), FieldContext()))
        spell(step)
    }
    type("typed")
    if scenario == "later" {
        writeConfig(on: true)
        _ = session.applySettings()  // as the shell does when the settings change
        spell("switched")
        type("typedOn")
    }
    settle(0.5)
    spell("end")
    fflush(stdout)
}
exit(0)
"""#
}
