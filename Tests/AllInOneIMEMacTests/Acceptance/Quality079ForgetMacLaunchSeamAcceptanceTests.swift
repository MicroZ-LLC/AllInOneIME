import Foundation
import Testing

@Suite(.serialized)
struct Quality079ForgetMacLaunchSeamAcceptanceTests {
    typealias Child = Quality079ForgetMacChild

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

    @Test func aFailedDeleteIsTriedAgainAtTheNextLaunch() throws {
        let home = try Child.home()
        defer { Child.remove(home) }
        let first = try Child.run(Child.today, "delete-fails", home: home)
        #expect(first["deleteFailed"] == "true", "setup: \(first)")
        let r = try Child.run(Child.launchSeam, "relaunch-finish", home: home)
        #expect(r["fileGone"] == "true", "the failed delete wasn't tried again at the launch: \(r)")
        #expect(r["shown"] == "", "\(r)")
    }

    @Test func aLaunchWithNoForgetUnderWayDeletesNothing() throws {
        let r = try Child.run(Child.launchSeam, "launch-nothing-pending")
        #expect(r["kept"] == "true", "the questions were deleted at a launch with nothing to forget: \(r)")
        #expect(r["rememberSaved"] == "true", "\(r)")
    }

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
    static let launchSeam = Kind(name: "launch", parts: [Quality079ForgetMacLaunchSeamAcceptanceTests.ways],
                                 ways: ["ForgetLaunchWays"])
}
