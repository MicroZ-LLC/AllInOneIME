import Foundation
import Testing

/// Acceptance test for F5 of the last UI fixes before 0.7.8 (aio-notes/fixafter078/SPEC.md), written from the spec by a
/// separate agent (AGENTS.md rules 11, 20). Seen on the owner's iMac: `~question`'s panel was 520 points wide while the
/// answer was awaited and 618 (light 622) once it was in; `~reply`'s panel's left edge moved from 65 to 35 points between
/// waiting and its answers. Spec: from waiting to the answer, the panel keeps its width and its left edge (it may grow in
/// height).
///
/// The real panel (Sources/AllInOneIME/CandidatePanel.swift, compiled with the core into a small program, as
/// CandidatePanelHeightTests does) shows the models the session makes (`Composer`, `PanelPresenter`): an `@question`
/// asked and an `@reply` asked, while waiting, then with the answer in, at the same caret, on one panel that stays up
/// (as it does while the answer comes); in English and in Chinese. Offscreen only: nothing is typed into another app.
@Suite(.serialized)
struct FixAfter078PanelSteadyTests {
    @Test func aQuestionsPanelKeepsItsWidthAndLeftEdgeWhenTheAnswerLands() throws {
        try PanelSteadyChild.run("question")
    }

    @Test func aReplysPanelKeepsItsWidthAndLeftEdgeWhenTheAnswersLand() throws {
        try PanelSteadyChild.run("reply")
    }
}

private enum PanelSteadyChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    static func run(_ scenario: String) throws {
        let result = try command(try compiled.get(), [scenario], timeout: 60)
        #expect(result.status == 0 && result.output.contains("STEADY PASS \(scenario)"), "\(result.output)")
    }

    /// The panel's own sources and `program`, against the core as `swift build` built it (.build/debug).
    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("panel-steady-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let products = repository.appendingPathComponent(".build/debug")
        let modules = fm.fileExists(atPath: products.appendingPathComponent("Modules").path)
            ? products.appendingPathComponent("Modules") : products
        var objects: [String] = []
        for module in ["AllInOneIMECore", "AllInOneIMEText", "AllInOneIMEScriptEngine", "Crypto"] {
            let aggregate = products.appendingPathComponent(module + ".o")
            if fm.fileExists(atPath: aggregate.path) {
                objects.append(aggregate.path)
            } else {
                objects += try fm.contentsOfDirectory(at: products.appendingPathComponent(module + ".build"), includingPropertiesForKeys: nil)
                    .filter { $0.pathExtension == "o" }.map(\.path)
            }
        }
        // The chat's look too: a conversation is drawn as a chat (`CandidateView.chatLook`).
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift", "CandidatePanel+ChatSelection.swift",
                       "CandidatePanel+ChatContinue.swift", "CommandIcons.swift", "LiveSettings.swift"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let executable = scratch.appendingPathComponent("steady")
        let arguments = ["swiftc", "-swift-version", "5", "-parse-as-library", "-I", modules.path,
                         "-Xlinker", "-weak_framework", "-Xlinker", "FoundationModels", "-framework", "AppKit"]
            + sources + [main.path] + objects + ["-o", executable.path]
        let result = try command(URL(fileURLWithPath: "/usr/bin/xcrun"), arguments, timeout: 300)
        guard result.status == 0 else { throw Failure(result.output) }
        return executable
    }

    static func command(_ executable: URL, _ arguments: [String], timeout: TimeInterval) throws -> (status: Int32, output: String) {
        // A file, not a pipe: the compiler's diagnostics can fill a pipe's buffer.
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("panel-steady-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close(); try? FileManager.default.removeItem(at: log) }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repository
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            throw Failure("\(executable.lastPathComponent) timed out after \(Int(timeout))s")
        }
        try handle.synchronize()
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }

    static let program = #"""
    import AllInOneIMECore
    import AppKit
    import Foundation

    /// English mode's engine: every key of a command's text goes into the draft.
    final class EnglishMode: PinyinEngine {
        func processKey(_ keycode: Int32, mask: Int32) -> Bool { false }
        func takeCommit() -> String? { nil }
        func snapshot() -> EngineSnapshot { EngineSnapshot(isAsciiMode: true) }
        func selectCandidate(onPage index: Int) -> Bool { false }
        func deleteCandidate(onPage index: Int) -> Bool { false }
        func commitComposition() -> String? { nil }
        var rawInput: String { "" }
        func clearComposition() {}
        func setAsciiMode(_ on: Bool) {}
    }

    @MainActor enum Steady {
        static var failures = 0
        static func expect(_ condition: Bool, _ message: @autoclosure () -> String) {
            if !condition { failures += 1; print("FAIL: \(message())") }
        }

        static let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
        static let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
        static let enter = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r")
        static let controlV = KeyEvent(keyCode: 0x09, characters: "\u{16}", charactersIgnoringModifiers: "v", modifiers: .control)

        /// A composer in English mode with "@name " picked.
        static func picked(_ name: String) -> Composer {
            let c = Composer(engine: EnglishMode(), voiceEnabled: false, actionKey: .enter)
            c.remembersQuestions = false
            c.commands = Command.catalog([])
            c.setInputMode(.english)
            _ = c.handleKeyDown(at)
            type(name, c)
            _ = c.handleKeyDown(tab)
            return c
        }

        static func type(_ text: String, _ c: Composer) {
            for character in text {
                _ = c.handleKeyDown(KeyEvent(keyCode: character == " " ? VirtualKey.space : 0, characters: String(character)))
            }
        }

        /// The request `effects` started: its id.
        static func started(_ effects: [Composer.Effect]) -> Int? {
            for effect in effects {
                switch effect {
                case let .startCommand(_, input: _, id: id), let .startConversion(input: _, id: id), let .startRefine(_, id: id): return id
                default: continue
                }
            }
            return nil
        }

        /// "@question ", a question, ⏎: the composer waiting, and the request's id.
        static func question() -> (Composer, Int)? {
            let c = picked("question")
            type("what is a monad in functional programming", c)
            guard let id = started(c.handleKeyDown(enter).effects), c.isQuestionChat else { return nil }
            return (c, id)
        }

        static let answer = "A monad is a way to chain steps that each return a value in a context, such as an optional value, a list "
            + "or a value that comes later. It gives two operations: one wraps a plain value in the context, the other passes the value "
            + "out of one step into the next and keeps the context. With them, code that would check for a missing value or a failure "
            + "after every step reads as a plain sequence of steps."

        /// "@reply ", a message pasted with ⌃V, ⏎: the composer waiting, and the request's id.
        static func reply() -> (Composer, Int)? {
            let c = picked("reply")
            let asked = c.handleKeyDown(controlV).effects
            guard let clipboard = asked.lazy.compactMap({ effect -> Int? in
                if case let .readClipboard(id) = effect { return id } else { return nil }
            }).first else { return nil }
            _ = c.pasted(.text("Hi, can you come in on Saturday to help with the release? We need someone for the morning shift."), id: clipboard)
            guard let id = started(c.handleKeyDown(enter).effects) else { return nil }
            return (c, id)
        }

        static let replies = ["Sure, I can come in on Saturday morning. What time should I be there?",
                              "Sorry, I already have plans this Saturday. Could someone else take the morning shift?",
                              "Let me check my schedule and get back to you by tonight."]

        /// The panel for `c` while waiting, then once `answer` is in for `id`, at one caret on one panel kept up: its width
        /// and left edge the same; it may grow in height.
        static func check(_ scenario: String, _ language: String, _ c: Composer, id: Int, answer: ConversionResult) {
            let presenter = PanelPresenter(config: .default, language: language)
            let main = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let caret = NSRect(x: main.minX + 300, y: main.maxY - 120, width: 1, height: 20)
            let panel = CandidatePanel()
            let waiting = presenter.model(for: c)
            panel.show(waiting, anchor: caret)
            let before = panel.frame
            _ = c.receive(answer, isFinal: true, id: id)
            let answered = presenter.model(for: c)
            expect(answered != waiting, "\(scenario) (\(language)): the answer isn't in: \(answered.rows.map(\.text))")
            panel.show(answered, anchor: caret)
            let after = panel.frame
            print("\(scenario) (\(language)): waiting \(before), answered \(after)")
            expect(abs(after.width - before.width) < 0.5,
                   "\(scenario) (\(language)): the panel was \(Int(before.width)) points wide while waiting, \(Int(after.width)) with the answer")
            expect(abs(after.minX - before.minX) < 0.5,
                   "\(scenario) (\(language)): its left edge moved from x \(Int(before.minX)) to x \(Int(after.minX))")
            panel.hide()
        }

        static func run(_ scenario: String) {
            for language in ["en", "zh-Hans"] {
                switch scenario {
                case "question":
                    guard let asked = question() else { return expect(false, "the question wasn't asked") }
                    check(scenario, language, asked.0, id: asked.1, answer: ConversionResult(versions: [CandidateLine(answer)]))
                case "reply":
                    guard let asked = reply() else { return expect(false, "@reply wasn't asked") }
                    check(scenario, language, asked.0, id: asked.1, answer: ConversionResult(versions: replies.map { CandidateLine($0) }))
                default:
                    print("unknown scenario \(scenario)")
                    exit(2)
                }
            }
        }
    }

    @main struct SteadyMain {
        @MainActor static func main() {
            let scenario = CommandLine.arguments.dropFirst().first ?? ""
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.prohibited)
            // A conversation drawn as a chat, as the input method sets it up (SessionServices+Mac.swift).
            CandidateView.chatLook = ChatPanelLook()
            Steady.run(scenario)
            print("\(Steady.failures == 0 ? "STEADY PASS" : "STEADY FAIL") \(scenario): \(Steady.failures) failures")
            exit(Steady.failures == 0 ? 0 : 1)
        }
    }
    """#
}
