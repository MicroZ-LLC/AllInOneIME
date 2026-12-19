import Foundation
import Testing

/// Quality review 0.7.9, privacy: a forget of the recent questions ("Remember recent questions" turned off) that a quit,
/// a crash or a failed delete left unfinished is finished at the next launch, before anything reads or syncs the
/// questions (the lead's decision, 2026-12-17: a record of the forget under way that survives the process; the product
/// never shows or syncs the questions while it is there).
///
/// THE SEAM THIS FILE NEEDS (it doesn't compile today: "type 'QuestionHistoryStore' has no member
/// 'finishForgetAtLaunch'"; the child compiles only when the test runs, so the test target builds):
///
///     /// At launch (`runServer`, main.swift, before `ICloudSyncController.shared.start()` and the first text field):
///     /// a forget left under way (its record) is done now: the questions file deleted (off the main thread) and the
///     /// switch saved off; the record goes once both are done, else it is tried again at the next launch.
///     static func finishForgetAtLaunch()
///
/// on `QuestionHistoryStore` (Sources/AllInOneIME/QuestionHistoryStore.swift). The first launch of each test is
/// Quality079ForgetMacAcceptanceTests' child (`today`), which needs no seam; the launch again is this file's child, in
/// the same home.
@Suite(.serialized)
struct Quality079ForgetMacLaunchSeamAcceptanceTests {
    typealias Child = Quality079ForgetMacChild

    /// The input method ended midway through the switch-off (`crash-after-mark`: before the clear ran and the switch was
    /// saved; `crash-after-save`: saved, the clear not run). Launched again: the file is deleted, the switch is saved
    /// off, nothing is listed, and the next sync puts nothing up.
    ///
    /// Expected today: FAIL (does not compile: the seam). Nothing records the forget under way (see
    /// Quality079ForgetMacAcceptanceTests.aCrashMidwayLeavesNothingShownOrSyncedAtTheNextLaunch).
    @Test(arguments: ["crash-after-mark", "crash-after-save"])
    func aForgetCutShortIsFinishedAtTheNextLaunch(_ crash: String) throws {
        let home = try Child.home()
        defer { Child.remove(home) }
        let first = try Child.run(Child.today, crash, home: home)
        #expect(first["onDiskAtCrash"] == "true", "setup: \(first)")
        let r = try Child.run(Child.launchSeam, "relaunch-finish", home: home)
        #expect(r["fileGone"] == "true", "the forgotten questions are still on disk after the launch: \(r)")
        #expect(r["rememberSaved"] == "false", "the switch isn't off after the launch: \(r)")
        #expect(r["shown"] == "", "\(r)")
        #expect(r["uploaded"] == "false", "\(r)")
    }

    /// The delete failed (the folder read-only); launched again with it writable: the forget is tried again and done.
    ///
    /// Expected today: FAIL (does not compile: the seam). A failed clear is only logged (QuestionHistoryStore.swift:54-55)
    /// and nothing tries it again.
    @Test func aFailedDeleteIsTriedAgainAtTheNextLaunch() throws {
        let home = try Child.home()
        defer { Child.remove(home) }
        let first = try Child.run(Child.today, "delete-fails", home: home)
        #expect(first["deleteFailed"] == "true", "setup: \(first)")
        let r = try Child.run(Child.launchSeam, "relaunch-finish", home: home)
        #expect(r["fileGone"] == "true", "the failed delete wasn't tried again at the launch: \(r)")
        #expect(r["shown"] == "", "\(r)")
    }

    /// Control: with no forget under way, the launch deletes nothing and leaves the switch as it is.
    @Test func aLaunchWithNoForgetUnderWayDeletesNothing() throws {
        let r = try Child.run(Child.launchSeam, "launch-nothing-pending")
        #expect(r["kept"] == "true", "the questions were deleted at a launch with nothing to forget: \(r)")
        #expect(r["rememberSaved"] == "true", "\(r)")
    }

    // MARK: The child's ways

    static let ways = #"""

    @MainActor
    enum ForgetLaunchWays {
        typealias F = Forget

        static func relaunchFinish() {
            F.useTemporaryICloud()
            QuestionHistoryStore.finishForgetAtLaunch()
            F.say("fileGone", F.pump(10) { !F.exists(F.questionsURL) })
            F.say("rememberSaved", F.rememberSaved())
            F.say("shown", F.shown().joined(separator: "|"))
            _ = F.syncRun()
            F.drainFileQueue()
            F.say("uploaded", F.inICloud().contains(F.secret))
        }

        static func nothingPending() {
            F.writeConfig(remember: true)
            F.seed([F.secret])
            QuestionHistoryStore.finishForgetAtLaunch()
            F.drainFileQueue()
            F.pump(0.5)
            F.say("kept", F.onDisk().contains(F.secret))
            F.say("rememberSaved", F.rememberSaved())
        }

        static func run(_ way: String) -> Bool {
            switch way {
            case "relaunch-finish": relaunchFinish()
            case "launch-nothing-pending": nothingPending()
            default: return false
            }
            return true
        }
    }

    """#
}

extension Quality079ForgetMacChild {
    /// The child that needs `QuestionHistoryStore.finishForgetAtLaunch()`.
    static let launchSeam = Kind(name: "launch", parts: [Quality079ForgetMacLaunchSeamAcceptanceTests.ways],
                                 ways: ["ForgetLaunchWays"])
}
