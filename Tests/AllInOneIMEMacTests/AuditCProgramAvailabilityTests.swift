import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

/// Whether a program is installed was looked up on the main thread (`ProgramAvailability.installed(_:lookUp:)`, H7: the
/// PATH's folders, LaunchServices, a folder on a network volume), each time one wasn't known. `installed(_:lookUpOffMain:)`
/// answers at once with what is known (never looked up: not installed) and looks the program up on a background queue,
/// one lookup per program at a time; an answer that differs is told (`changed`, on the main thread) and answered from
/// then on without a lookup. The synchronous method and its tests (ShellReadinessTests) stay as they were.
@MainActor
struct AuditCProgramAvailabilityTests {
    /// How often `changed` was told, and how often off the main thread.
    final class Told {
        var count = 0
        var offMain = 0
    }

    static func programs(_ readiness: ShellReadiness = ShellReadiness(ready: true), told: Told) -> ProgramAvailability {
        ProgramAvailability(readiness: readiness) {
            told.count += 1
            if !Thread.isMainThread { told.offMain += 1 }
        }
    }

    /// A lookup that waits (a folder on a network volume) holds nothing: the answer at once, not installed until the
    /// lookup answers; asked again meanwhile, no second lookup; its answer told once, then answered without a lookup.
    @Test func aLookupThatWaitsNeverHoldsTheMainThread() async {
        let told = Told()
        let programs = Self.programs(told: told)
        let runs = AuditCRuns(), gate = AuditCGate()
        let asked = Date()
        let first = programs.installed("codex", lookUpOffMain: {
            runs.ran()
            gate.wait()
            return true
        })
        let took = Date().timeIntervalSince(asked)
        defer { gate.open() }
        #expect(!first, "never looked up: taken as not installed until the lookup answers")
        #expect(took < 0.05, "waited \(took) s for the lookup")
        #expect(await AuditCWait.eventually { runs.count == 1 }, "never looked up")
        let meanwhile = programs.installed("codex", lookUpOffMain: { runs.ran(); return true })
        #expect(!meanwhile, "asked again meanwhile")
        #expect(told.count == 0, "told before the lookup answered")
        gate.open()
        #expect(await AuditCWait.eventually { told.count == 1 }, "the new answer never told")
        let answered = programs.installed("codex", lookUpOffMain: { runs.ran(); return false })
        #expect(answered, "the answer found isn't given")
        await AuditCWait.settle()
        #expect(runs.count == 1, "\(runs.count) lookups: one was enough")
        #expect(runs.onMainThread == 0, "looked up on the main thread")
        #expect(told.count == 1 && told.offMain == 0, "told \(told.count) times, \(told.offMain) off the main thread")
    }

    /// Forgotten (the settings window opens): the answer known is given at once, the program looked up again; told only
    /// where the new answer differs.
    @Test func forgottenTheOldAnswerIsGivenWhileItLooksAgain() async {
        let told = Told()
        let programs = Self.programs(told: told)
        let runs = AuditCRuns()
        _ = programs.installed("claude", lookUpOffMain: { runs.ran(); return true })
        #expect(await AuditCWait.eventually { told.count == 1 })
        let known = programs.installed("claude", lookUpOffMain: { runs.ran(); return true })
        #expect(known)

        programs.forget()
        let gate = AuditCGate()
        defer { gate.open() }
        let forgotten = programs.installed("claude", lookUpOffMain: {
            runs.ran()
            gate.wait()
            return true
        })
        #expect(forgotten, "forgotten: not the answer known before")
        #expect(await AuditCWait.eventually { runs.count == 2 }, "not looked up again")
        gate.open()
        await AuditCWait.settle()
        #expect(told.count == 1, "the same answer told again")
        let same = programs.installed("claude", lookUpOffMain: { runs.ran(); return false })
        #expect(same)
        await AuditCWait.settle()
        #expect(runs.count == 2, "looked up again though the answer was in")

        programs.forget()
        let before = programs.installed("claude", lookUpOffMain: { runs.ran(); return false })
        #expect(before, "the answer known before, at once")
        #expect(await AuditCWait.eventually { told.count == 2 }, "a different answer not told")
        let changed = programs.installed("claude", lookUpOffMain: { runs.ran(); return true })
        #expect(!changed)
        await AuditCWait.settle()
        #expect(runs.count == 3)
        #expect(runs.onMainThread == 0, "looked up on the main thread")
    }

    /// An answer found before the login shell answered (`ShellReadiness` not ready: the fallback PATH) isn't kept: the
    /// program is looked up again once the shell has answered, and that answer is.
    @Test func anAnswerFoundBeforeTheShellAnsweredIsLookedUpAgain() async {
        let told = Told()
        let readiness = ShellReadiness()
        let programs = Self.programs(readiness, told: told)
        let runs = AuditCRuns()
        let first = programs.installed("kiro-cli", lookUpOffMain: { runs.ran(); return true })
        #expect(!first)
        #expect(await AuditCWait.eventually { runs.count == 1 }, "never looked up")
        await AuditCWait.settle()

        readiness.markReady()
        let again = await AuditCWait.eventually {
            _ = programs.installed("kiro-cli", lookUpOffMain: { runs.ran(); return true })
            return runs.count == 2
        }
        #expect(again, "not looked up again once the shell answered")
        let kept = await AuditCWait.eventually { programs.installed("kiro-cli", lookUpOffMain: { runs.ran(); return true }) }
        #expect(kept, "the answer found once the shell answered isn't given")
        await AuditCWait.settle()
        _ = programs.installed("kiro-cli", lookUpOffMain: { runs.ran(); return true })
        await AuditCWait.settle()
        #expect(runs.count == 2, "\(runs.count) lookups: the answer found once the shell answered isn't kept")
        #expect(runs.onMainThread == 0, "looked up on the main thread")
    }
}
