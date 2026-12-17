import Foundation
import Testing

/// Quality review 0.7.9, privacy: Settings doesn't say the recent questions are forgotten before they are (the lead's
/// decision, 2026-12-17): while the delete isn't done, or after it failed, Settings must not show "No questions saved."
/// and "Forget (0)" as if it were done; the wording is the implementer's (through the interface catalog), so the tests
/// look at the model's state, not at words.
///
/// THE SEAM THIS FILE NEEDS (it doesn't compile today: "value of type 'SettingsModel' has no member
/// 'forgettingQuestions'"; the child compiles only when the test runs, so the test target builds):
///
///     /// The questions' forget (the switch turned off) isn't confirmed yet: from the switch-off until the file's delete
///     /// is done, and still after it failed (until a later try is done). The row under the switch says so in place of
///     /// the count.
///     @Published private(set) var forgettingQuestions: Bool
///
/// on `SettingsModel` (Sources/AllInOneIME/SettingsWindow.swift), set by `forgetQuestions` and the clear's outcome.
@Suite(.serialized)
struct Quality079ForgetMacSettingsSeamAcceptanceTests {
    typealias Child = Quality079ForgetMacChild
    static func run(_ way: String) throws -> [String: String] { try Child.run(Child.settingsSeam, way) }

    /// The clear waits in its queue (a write under way): Settings shows the forget as not confirmed; once it ran, as
    /// done, with 0 questions.
    ///
    /// Expected today: FAIL (does not compile: the seam). `forgetQuestions` sets the count to 0 at once
    /// (SettingsWindow.swift:106), before the clear ran (QuestionHistoryStore.swift:44): "No questions saved."
    @Test func settingsShowsTheForgetAsNotConfirmedUntilTheDeleteIsDone() throws {
        let r = try Self.run("pending-held")
        #expect(r["fileWhileHeld"] == "true", "setup: \(r)")
        #expect(r["pendingWhileHeld"] == "true", "Settings says it's done while the delete waits: \(r)")
        #expect(r["pendingAfter"] == "false" && r["countAfter"] == "0", "\(r)")
    }

    /// The delete fails (the folder read-only): Settings keeps showing the forget as not confirmed, also once it reads
    /// the count again (as when its window becomes key, `refreshRecentQuestions`).
    ///
    /// Expected today: FAIL (does not compile: the seam). The clear's outcome reaches nothing but the log
    /// (QuestionHistoryStore.swift:49-56): Settings shows "No questions saved.", then, read again, the questions'
    /// count as if they were kept (SettingsWindow.swift:110-112, SettingsWindow+Key.swift:23).
    @Test func settingsShowsAFailedDeleteAsNotDone() throws {
        let r = try Self.run("pending-failed")
        #expect(r["deleteFailed"] == "true", "setup: \(r)")
        #expect(r["pendingAfterFailure"] == "true", "Settings says the questions are forgotten after the delete failed: \(r)")
        #expect(r["pendingAfterRefresh"] == "true", "\(r)")
    }

    /// Control: with no forget, nothing is pending, and the count is the questions kept.
    @Test func withNoForgetNothingIsPending() throws {
        let r = try Self.run("pending-none")
        #expect(r["pending"] == "false" && r["count"] == "1", "\(r)")
    }

    // MARK: The child's ways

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
    /// The child that needs `SettingsModel.forgettingQuestions`.
    static let settingsSeam = Kind(name: "settings", parts: [Quality079ForgetMacSettingsSeamAcceptanceTests.ways],
                                   ways: ["ForgetSettingsWays"])
}
