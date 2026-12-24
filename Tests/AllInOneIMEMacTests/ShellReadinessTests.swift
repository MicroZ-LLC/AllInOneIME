import Foundation
import Testing
import AllInOneIMECore

@MainActor
struct ShellReadinessTests {
    final class Count {
        var value = 0
    }

    func eventually(_ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(10)
        while !condition() {
            if Date() >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return true
    }

    @Test func beforeTheShellAnswersTheMainThreadTakesTheFallback() {
        let reads = Locked(initialState: 0)
        let readiness = ShellReadiness { reads.withLock { $0 += 1 } }
        #expect(!readiness.isReady)
        #expect(Thread.isMainThread)
        for _ in 0..<3 {
            #expect(readiness.value(fallback: "/fallback") {
                Issue.record("waited for the login shell on the main thread")
                return "/login"
            } == "/fallback")
        }
        #expect(reads.withLock { $0 } == 1, "the shell is read once, in the background")
        #expect(readiness.value(onMainThread: false, fallback: "/fallback") { "/login" } == "/login")

        readiness.markReady()
        #expect(readiness.isReady)
        #expect(readiness.value(fallback: "/fallback") { "/login" } == "/login", "the shell's, once it has answered")
        readiness.start()
        #expect(reads.withLock { $0 } == 1, "not read again")
    }

    @Test func whatWaitsForTheShellRunsOnTheMainThreadOnceItAnswers() async {
        let reads = Locked(initialState: 0)
        let readiness = ShellReadiness { reads.withLock { $0 += 1 } }
        let ran = Count()
        readiness.whenReady {
            #expect(Thread.isMainThread)
            ran.value += 1
        }
        #expect(reads.withLock { $0 } == 1, "waiting for it starts the read")
        try? await Task.sleep(for: .milliseconds(50))
        #expect(ran.value == 0, "not before it answered")
        DispatchQueue.global().async { readiness.markReady() }
        #expect(await eventually { ran.value == 1 })
        readiness.markReady()
        readiness.whenReady { ran.value += 10 }
        #expect(await eventually { ran.value == 11 })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(ran.value == 11, "each ran once")
        #expect(reads.withLock { $0 } == 1)
    }

    @Test func anAnswerFoundBeforeTheShellAnsweredIsNotKept() async {
        let readiness = ShellReadiness()
        let changed = Count()
        let programs = ProgramAvailability(readiness: readiness) { changed.value += 1 }
        var lookups = 0
        func lookUp(found: Bool) -> () -> Bool {
            { lookups += 1; return found }
        }
        #expect(!programs.installed("codex", lookUp: lookUp(found: false)))
        #expect(!programs.installed("codex", lookUp: lookUp(found: false)))
        #expect(!programs.installed("kiro-cli", lookUp: lookUp(found: false)))
        #expect(lookups == 3, "looked up each time: nothing kept")
        try? await Task.sleep(for: .milliseconds(50))
        #expect(changed.value == 0)

        readiness.markReady()
        #expect(await eventually { changed.value == 1 }, "asked again once the shell answered")
        #expect(programs.installed("codex", lookUp: lookUp(found: true)))
        #expect(programs.installed("codex", lookUp: lookUp(found: false)), "kept")
        #expect(lookups == 4)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(changed.value == 1, "told once, however often it was asked before")

        programs.forget()
        #expect(!programs.installed("codex", lookUp: lookUp(found: false)))
        #expect(lookups == 5)
    }

    @Test func onceTheShellHasAnsweredAnswersAreKept() async {
        let changed = Count()
        let programs = ProgramAvailability(readiness: ShellReadiness(ready: true)) { changed.value += 1 }
        var lookups = 0
        #expect(programs.installed("claude") { lookups += 1; return true })
        #expect(programs.installed("claude") { lookups += 1; return false })
        #expect(lookups == 1)
        programs.pretend("claude", installed: false)
        #expect(!programs.installed("claude") { lookups += 1; return true })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(changed.value == 0 && lookups == 1)
    }
}

struct ShellEnvironmentReadinessTests {
    @Test func readyOnceTheLoginShellHasAnswered() async {
        _ = ShellEnvironment.login
        #expect(ShellEnvironment.readiness.isReady)
        #expect(ShellEnvironment.path == ShellEnvironment.current["PATH"])
        let onMain = await MainActor.run { ShellEnvironment.path }
        #expect(onMain == ShellEnvironment.current["PATH"])
    }

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    @Test func theInputMethodsLookupsNeverWaitForTheShellOnTheMainThread() throws {
        let sessions = try code("Sources/AllInOneIME/ClaudeSessionMac.swift")
        #expect(!sessions.contains("ShellEnvironment.current["), "a lookup on the PATH that waits")
        let terminal = try code("Sources/AllInOneIME/TerminalLauncher.swift")
        #expect(!terminal.contains("ShellEnvironment.current"), "the script's PATH waited for")
        #expect(terminal.components(separatedBy: "write(path: ShellEnvironment.path)").count == 3,
                "written with the PATH known now, again with the shell's in the background")
        let availability = try code("Sources/AllInOneIME/AgentSettings.swift")
        #expect(availability.contains("ProgramAvailability") && !availability.contains("ShellEnvironment.current"))
        let main = try code("Sources/AllInOneIME/main.swift")
        #expect(main.contains("ShellEnvironment.warmUp()"))
    }
}
