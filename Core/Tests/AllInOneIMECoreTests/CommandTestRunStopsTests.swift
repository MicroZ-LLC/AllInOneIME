import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// A custom command's Test run in the settings service (`SettingsService.commandTest`, the Mac's document's) is the
/// command's as it was when it started: saving the command or deleting it stops a run still under way (its request is
/// answered `cancelled`, its program stopped), and what that run finds after never shows on the command of that name,
/// not even on one made again with the name. A config file of its own; the command is a `run` one (a prompt command is
/// an AI command since 0.7.8, edited in AI → AI commands, not on the Commands page), a shell line that notes what it
/// says in `ran` as it starts, waits while `held` is there, then notes it in `answered` and prints it.
@Suite(.serialized, MemorySecrets())
struct CommandTestRunStopsTests {
    /// Holds a run's start (`actionStarts`) until it's opened.
    final class Gate: Sendable {
        private let state = Locked<(open: Bool, waiting: [CheckedContinuation<Void, Never>])>(initialState: (false, []))

        func wait() async {
            await withCheckedContinuation { continuation in
                let open = state.withLock { state -> Bool in
                    if !state.open { state.waiting.append(continuation) }
                    return state.open
                }
                if open { continuation.resume() }
            }
        }

        func open() {
            let waiting = state.withLock { state -> [CheckedContinuation<Void, Never>] in
                state.open = true
                defer { state.waiting = [] }
                return state.waiting
            }
            waiting.forEach { $0.resume() }
        }
    }

    private func fixture() throws -> (SettingsService, URL) {
        let dir = TestScratch.temporary("command-test-run-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("config.json")
        try Data(#"{"provider":"openai"}"#.utf8).write(to: file)
        return (SettingsService(store: SettingsStore(configURL: file), platform: .mac,
                                library: PluginLibrary(directory: dir.appendingPathComponent("plugins"))), file)
    }

    /// The command `name`, run in `dir`: it adds `said` to `ran` as it starts, waits while `held` is there, then adds it
    /// to `answered` and prints it.
    private func definition(_ said: String, name: String = "polite", in dir: URL) -> AIConfig.JSONValue {
        let (ran, held, answered) = (dir.appendingPathComponent("ran").path, dir.appendingPathComponent("held").path,
                                     dir.appendingPathComponent("answered").path)
        let line = "echo '\(said)' >> '\(ran)'; while [ -e '\(held)' ]; do sleep 0.02; done; echo '\(said)' >> '\(answered)'; echo '\(said)'"
        return .object(["name": .string(name), "type": .string("run"), "argv": .array(["/bin/sh", "-c", line].map(AIConfig.JSONValue.string))])
    }

    /// What the runs said as they started, in order: none ran, empty.
    private func ran(in dir: URL) -> [String] {
        let text = (try? String(contentsOf: dir.appendingPathComponent("ran"), encoding: .utf8)) ?? ""
        return text.split(separator: "\n").map(String.init)
    }

    private func item(_ service: SettingsService) -> SettingsDocument.Item? {
        service.document().field("commands.custom")?.items?.first { $0.id == "polite" }
    }

    private func test(_ service: SettingsService) async -> Result<SettingsActionOutcome, SettingsProblem> {
        await service.perform(SettingsAction(field: "commands.custom", name: "test", item: "polite", value: .string("hi")))
    }

    @Test(arguments: ["save", "delete"])
    func aSaveOrADeleteStopsTheRunAndWhatItFindsNeverShows(_ change: String) async throws {
        let (service, file) = try fixture()
        let dir = file.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: dir) }
        try await service.perform(SettingsAction(field: "commands.custom", name: "save", value: definition("Be polite", in: dir))).get()
        // Its program holds its answer until `held` goes.
        let held = dir.appendingPathComponent("held")
        try Data().write(to: held)
        let run = Task { await test(service) }
        for _ in 0..<500 where ran(in: dir).isEmpty { try await Task.sleep(nanoseconds: 10_000_000) }
        try #require(ran(in: dir) == ["Be polite"] && item(service)?.running == true)

        if change == "save" {
            try await service.perform(SettingsAction(field: "commands.custom", name: "save", item: "polite",
                                                     value: definition("Be very polite", in: dir))).get()
        } else {
            try await service.perform(SettingsAction(field: "commands.custom", name: "delete", item: "polite")).get()
            try await service.perform(SettingsAction(field: "commands.custom", name: "save", value: definition("Be brief", in: dir))).get()
        }
        // Stopped at once: no longer shown running, though its program hasn't answered.
        #expect(item(service)?.running != true)

        // Let go after: its request is answered `cancelled`, its program was stopped with it (it never answers), and
        // what it would have found never shows on the command of that name.
        try FileManager.default.removeItem(at: held)
        let result = await run.value
        guard case let .failure(problem) = result else { Issue.record("the run went on: \(result)"); return }
        #expect(problem.code == .cancelled)
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(ran(in: dir) == ["Be polite"] && !FileManager.default.fileExists(atPath: dir.appendingPathComponent("answered").path))
        let shown = try #require(item(service))
        #expect(shown.detail?.contains("Be polite") != true, "\(shown.detail ?? "")")
    }

    /// Saved or deleted right after its Test run was asked for, before the run started: nothing runs at all, neither the
    /// command as it was nor as it is now (no program starts), and the request is answered `cancelled`.
    @Test(arguments: ["save", "delete"])
    func aSaveOrADeleteBeforeTheRunStartsRunsNothing(_ change: String) async throws {
        let (service, file) = try fixture()
        let dir = file.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: dir) }
        try await service.perform(SettingsAction(field: "commands.custom", name: "save", value: definition("Be polite", in: dir))).get()
        let (gate, started) = (Gate(), Locked(initialState: false))
        service.actionStarts = {
            started.withLock { $0 = true }
            await gate.wait()
        }
        let run = Task { await test(service) }
        for _ in 0..<500 where !started.withLock({ $0 }) { try await Task.sleep(nanoseconds: 10_000_000) }
        try #require(started.withLock { $0 } && item(service)?.running == true)

        if change == "save" {
            try await service.perform(SettingsAction(field: "commands.custom", name: "save", item: "polite",
                                                     value: definition("Be very polite", in: dir))).get()
        } else {
            try await service.perform(SettingsAction(field: "commands.custom", name: "delete", item: "polite")).get()
            try await service.perform(SettingsAction(field: "commands.custom", name: "save", value: definition("Be brief", in: dir))).get()
        }
        gate.open()
        let result = await run.value
        guard case let .failure(problem) = result else { Issue.record("the run went on: \(result)"); return }
        #expect(problem.code == .cancelled)
        // What the stopped run would still do, given the time.
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(ran(in: dir).isEmpty)
        #expect(item(service)?.detail?.contains("Be ") != true)  // no run's output ("Be …") on it
    }

    /// A Test run is the command as it was when it was asked for: changed in config.json by something else meanwhile (a
    /// sync, an editor), which stops nothing, the run runs the program it had, and what it finds isn't shown on the
    /// command as it is now (answered `cancelled`).
    @Test func aRunIsTheCommandAsItWasWhenAskedFor() async throws {
        let (service, file) = try fixture()
        let dir = file.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: dir) }
        try await service.perform(SettingsAction(field: "commands.custom", name: "save", value: definition("Be polite", in: dir))).get()
        let (gate, started) = (Gate(), Locked(initialState: false))
        service.actionStarts = {
            started.withLock { $0 = true }
            await gate.wait()
        }
        let run = Task { await test(service) }
        for _ in 0..<500 where !started.withLock({ $0 }) { try await Task.sleep(nanoseconds: 10_000_000) }
        try #require(started.withLock { $0 })

        let edited = try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: "Be polite", with: "Be rude")
        try #require(edited.contains("Be rude"))
        try Data(edited.utf8).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(5)], ofItemAtPath: file.path)
        service.checkForChanges()
        try #require(item(service)?.running == true)

        gate.open()
        let result = await run.value
        #expect(ran(in: dir) == ["Be polite"])
        guard case let .failure(problem) = result else { Issue.record("shown on the command as it is now: \(result)"); return }
        #expect(problem.code == .cancelled)
        #expect(item(service)?.detail?.contains("Be polite") != true)
    }

    /// Another command saved while a Test run is under way stops nothing: the run's answer shows on its command.
    @Test func anotherCommandSavedMeanwhileLeavesTheRunAsItIs() async throws {
        let (service, file) = try fixture()
        let dir = file.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: dir) }
        try await service.perform(SettingsAction(field: "commands.custom", name: "save", value: definition("Be polite", in: dir))).get()
        let (gate, started) = (Gate(), Locked(initialState: false))
        service.actionStarts = {
            started.withLock { $0 = true }
            await gate.wait()
        }
        let run = Task { await test(service) }
        for _ in 0..<500 where !started.withLock({ $0 }) { try await Task.sleep(nanoseconds: 10_000_000) }
        try #require(started.withLock { $0 })
        try await service.perform(SettingsAction(field: "commands.custom", name: "save",
                                                 value: definition("Be brief", name: "brief", in: dir))).get()
        gate.open()
        let result = await run.value
        #expect(try result.get().message == "✓ Be polite")
        #expect(item(service)?.detail?.contains("Be polite") == true)
    }

    /// `CommandTrial.run` stopped before it starts runs nothing: no snippet filled, no AI asked, no program.
    @Test(arguments: [CustomCommand(name: "sig", type: .snippet, text: "Best, {input}"),
                      CustomCommand(name: "polite", type: .prompt, prompt: "Be polite"),
                      CustomCommand(name: "upper", type: .run, argv: ["/usr/bin/touch", "{input}"])])
    func aTrialStoppedBeforeItStartsRunsNothing(_ command: CustomCommand) async throws {
        let dir = TestScratch.temporary("command-trial-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let touched = dir.appendingPathComponent("ran").path
        let asked = Locked(initialState: false)
        let trial = Task { () -> Error? in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await CommandTrial.run(command, sample: command.type == .run ? touched : "Ann") { _, _ in
                    asked.withLock { $0 = true }
                    return "an answer"
                }
                return nil
            } catch {
                return error
            }
        }
        let error = await trial.value
        #expect(error is CancellationError, "\(String(describing: error))")
        #expect(!asked.withLock { $0 } && !FileManager.default.fileExists(atPath: touched))
    }
}
