import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

@Suite(.serialized)
@MainActor
struct AuditCReviewProgramAvailabilityTests {
    static func programs() -> ProgramAvailability {
        ProgramAvailability(readiness: ShellReadiness(ready: true))
    }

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
