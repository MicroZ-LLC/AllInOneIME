import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

/// The review of 0.7.8's freeze audit, part C: `ProgramAvailability.forget()` (the settings window opening: a program
/// installed or removed since) must look each program up anew. A lookup off the main thread that started before
/// `forget` and answers after it found the program as it was before: its answer is never kept, and an ask after
/// `forget` doesn't wait on it, it looks the program up again; that lookup's answer is the one given and kept.
@Suite(.serialized)
@MainActor
struct AuditCReviewProgramAvailabilityTests {
    static func programs() -> ProgramAvailability {
        ProgramAvailability(readiness: ShellReadiness(ready: true))
    }

    /// A lookup held (a folder on a network volume) finds `codex` installed; meanwhile it is forgotten (removed since).
    /// Once the old lookup answers, the next ask looks it up again, and what that finds (not installed) is given from
    /// then on, without another lookup.
    @Test func aLookupStartedBeforeForgetIsNeverKept() async {
        let programs = Self.programs()
        let old = AuditCRuns(), gate = AuditCGate()
        defer { gate.open() }
        _ = programs.installed("codex", lookUpOffMain: {
            old.ran()
            gate.wait()
            return true
        })
        #expect(await AuditCWait.eventually { old.count == 1 }, "never looked up")
        programs.forget()
        gate.open()
        await AuditCWait.settle()

        let fresh = AuditCRuns()
        _ = programs.installed("codex", lookUpOffMain: {
            fresh.ran()
            return false
        })
        #expect(await AuditCWait.eventually(within: 1) { fresh.count == 1 },
                "not looked up anew after forget(): the answer of the lookup started before it was kept")
        await AuditCWait.settle()
        let later = AuditCRuns()
        let given = programs.installed("codex", lookUpOffMain: {
            later.ran()
            return false
        })
        #expect(!given, "the answer of the lookup started before forget() is given: installed")
        await AuditCWait.settle()
        #expect(later.count == 0, "the answer looked up after forget() isn't kept: looked up \(later.count) more time(s)")
    }

    /// The same while the old lookup still runs: an ask after `forget` starts a lookup of its own, not waiting on the
    /// old one; once both have answered, the new one's answer (not installed) is given and kept.
    @Test func anAskAfterForgetLooksUpAgainWhileAnOldLookupRuns() async {
        let programs = Self.programs()
        let old = AuditCRuns(), gate = AuditCGate()
        defer { gate.open() }
        _ = programs.installed("codex", lookUpOffMain: {
            old.ran()
            gate.wait()
            return true
        })
        #expect(await AuditCWait.eventually { old.count == 1 }, "never looked up")
        programs.forget()

        let fresh = AuditCRuns()
        _ = programs.installed("codex", lookUpOffMain: {
            fresh.ran()
            return false
        })
        #expect(await AuditCWait.eventually(within: 1) { fresh.count == 1 },
                "no lookup started after forget(): the ask waits on the one started before it")
        gate.open()
        await AuditCWait.settle()
        let later = AuditCRuns()
        let given = await AuditCWait.eventually(within: 1) {
            !programs.installed("codex", lookUpOffMain: {
                later.ran()
                return false
            })
        }
        #expect(given, "the answer of the lookup started before forget() is given: installed")
    }
}
