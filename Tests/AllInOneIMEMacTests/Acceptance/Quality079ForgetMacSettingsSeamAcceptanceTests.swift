import Foundation
import Testing

@Suite(.serialized)
struct Quality079ForgetMacSettingsSeamAcceptanceTests {
    typealias Child = Quality079ForgetMacChild
    static func run(_ way: String) throws -> [String: String] { try Child.run(Child.settingsSeam, way) }

    @Test func settingsShowsTheForgetAsNotConfirmedUntilTheDeleteIsDone() throws {
        let r = try Self.run("pending-held")
        #expect(r["fileWhileHeld"] == "true", "setup: \(r)")
        #expect(r["pendingWhileHeld"] == "true", "Settings says it's done while the delete waits: \(r)")
        #expect(r["pendingAfter"] == "false" && r["countAfter"] == "0", "\(r)")
    }

    @Test func settingsShowsAFailedDeleteAsNotDone() throws {
        let r = try Self.run("pending-failed")
        #expect(r["deleteFailed"] == "true", "setup: \(r)")
        #expect(r["pendingAfterFailure"] == "true", "Settings says the questions are forgotten after the delete failed: \(r)")
        #expect(r["pendingAfterRefresh"] == "true", "\(r)")
    }

    @Test func withNoForgetNothingIsPending() throws {
        let r = try Self.run("pending-none")
        #expect(r["pending"] == "false" && r["count"] == "1", "\(r)")
    }

    static let ways = #"""

    @MainActor
    enum ForgetSettingsWays {
        typealias F = Forget

        static func held() {
            F.writeConfig(remember: true)
            F.seed([F.secret])
            let model = F.openSettings()
            let gate = F.holdFileQueue()
            F.turnOff(saved: true)
            F.say("fileWhileHeld", F.exists(F.questionsURL))
            F.say("pendingWhileHeld", model.forgettingQuestions)
            gate.open()
            F.drainFileQueue()
            F.say("pendingAfter", model.forgettingQuestions)
            model.refreshRecentQuestions()
            F.say("countAfter", model.recentQuestions)
        }

        static func failed() {
            F.writeConfig(remember: true)
            F.seed([F.secret])
            let model = F.openSettings()
            let folder = F.questionsURL.deletingLastPathComponent().path
            F.must("the folder read-only") { try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder) }
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
            F.turnOff(saved: true)
            F.drainFileQueue()
            F.say("deleteFailed", F.exists(F.questionsURL))
            F.say("pendingAfterFailure", model.forgettingQuestions)
            model.refreshRecentQuestions()
            F.say("pendingAfterRefresh", model.forgettingQuestions)
        }

        static func none() {
            F.writeConfig(remember: true)
            F.seed([F.secret])
            let model = F.openSettings()
            F.say("pending", model.forgettingQuestions)
            F.say("count", model.recentQuestions)
        }

        static func run(_ way: String) -> Bool {
            switch way {
            case "pending-held": held()
            case "pending-failed": failed()
            case "pending-none": none()
            default: return false
            }
            return true
        }
    }

    """#
}

extension Quality079ForgetMacChild {
    static let settingsSeam = Kind(name: "settings", parts: [Quality079ForgetMacSettingsSeamAcceptanceTests.ways],
                                   ways: ["ForgetSettingsWays"])
}
