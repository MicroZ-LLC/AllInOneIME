import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

@MainActor
struct CommandEditorTrialTests {
    actor Answers {
        private var given = Set<String>()
        private var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]
        private(set) var asked: [String] = []

        func answer(_ sample: String) async -> String {
            asked.append(sample)
            if !given.contains(sample) {
                await withCheckedContinuation { waiting[sample, default: []].append($0) }
            }
            return "the answer to \(sample)"
        }

        func give(_ sample: String) {
            given.insert(sample)
            waiting.removeValue(forKey: sample)?.forEach { $0.resume() }
        }
    }

    private let polite = CustomCommand(name: "polite", type: .prompt, prompt: "Be polite")

    private func eventually(timeout: Double = 5, _ condition: () async -> Bool) async throws -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await condition() { return true }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        return await condition()
    }

    @Test func sampleBNeverShowsWhatTheRunOnSampleAGave() async throws {
        let (trial, answers) = (CommandEditorTrial(sample: "A"), Answers())
        trial.start(polite) { _, sample in await answers.answer(sample) }
        #expect(trial.outcome == .running)
        #expect(try await eventually { await answers.asked == ["A"] })

        trial.sample = "B"
        #expect(trial.outcome == nil && trial.sample == "B")
        await answers.give("A")
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(trial.outcome == nil)

        trial.start(polite) { _, sample in await answers.answer(sample) }
        #expect(trial.outcome == .running)
        await answers.give("B")
        #expect(try await eventually { trial.outcome == .passed("the answer to B") })
        trial.sample = "B"
        #expect(trial.outcome == .passed("the answer to B"))
        trial.sample = "C"
        #expect(trial.outcome == nil)
    }

    @Test func aRunStartedAfterAnotherIsTheOnlyOneShownAndAStoppedOneNever() async throws {
        let (trial, answers) = (CommandEditorTrial(sample: "A"), Answers())
        trial.start(polite) { _, _ in await answers.answer("first") }
        #expect(try await eventually { await answers.asked == ["first"] })
        trial.start(polite) { _, _ in await answers.answer("second") }
        await answers.give("second")
        #expect(try await eventually { trial.outcome == .passed("the answer to second") })
        await answers.give("first")
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(trial.outcome == .passed("the answer to second"))

        trial.start(polite) { _, _ in await answers.answer("stopped") }
        #expect(try await eventually { await answers.asked.contains("stopped") })
        trial.stop()
        #expect(trial.outcome == nil)
        await answers.give("stopped")
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(trial.outcome == nil)
    }

    @Test func aRunShowsWhyItGaveNothing() async throws {
        let trial = CommandEditorTrial()
        trial.start(polite) { _, _ in "unused" }
        #expect(try await eventually { trial.outcome != .running })
        guard case let .failed(reason)? = trial.outcome else { Issue.record("\(String(describing: trial.outcome))"); return }
        #expect(!reason.isEmpty)
    }

    @Test func theEditorUsesItsTrial() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Sources/AllInOneIME/CommandEditor.swift"), encoding: .utf8)
        #expect(source.contains("text: $trial.sample") && source.contains(".onChange(of: runnable) { trial.stop() }"))
        #expect(source.contains(".confirmationDialog(CommandTrial.confirmation(config),") && !source.contains("This sends the sample to"))
    }
}
