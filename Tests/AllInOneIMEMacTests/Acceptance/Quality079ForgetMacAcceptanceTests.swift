import Foundation
import Testing

/// Quality review 0.7.9, privacy: "Remember recent questions" turned off in Settings forgets the questions on this Mac
/// for good (the lead's decisions, 2026-12-17). Today the shell does it in three steps (`SettingsModel.forgetQuestions`,
/// SettingsWindow.swift:101-107, from `SettingsStore.setRememberQuestions`): (1) the forgotten mark at once
/// (`ICloudSyncController.questionsForgotten`, ICloudSyncController.swift:393), (2) the file's clear queued on the
/// questions' file queue (`QuestionHistoryStore.clear`, QuestionHistoryStore.swift:31-57), (3) the switch saved by the
/// window's `.onChange` (SettingsWindow.swift:2413). Decided:
/// - after the switch-off, no question from before is shown at any later moment (Settings' count, the lists, after a
///   launch again), and no questions file with content is left once it is done; a quit or crash midway is finished at
///   the next launch before anything reads or syncs the questions;
/// - a failed delete never shows them again, and is tried again;
/// - quitting waits for the questions' writes within the quit's time;
/// - a switch-off that came from another Mac through iCloud deletes nothing here and leaves no mark (kept, a control).
///
/// The ways run in a child (`Quality079ForgetMacChild`), in a home of the test's; the race with a sync run is held at
/// the engine's own seam (`beforeQuestionsCommit`) and the questions' file queue held by a gate: no timing decides.
@Suite(.serialized)
struct Quality079ForgetMacAcceptanceTests {
    typealias Child = Quality079ForgetMacChild
    static func run(_ way: String) throws -> [String: String] { try Child.run(Child.today, way) }

    // MARK: Controls: what passes today and must keep passing

    /// Control. Off, nothing in between, then on again: the file goes, Settings counts 0, the switch is saved off, and
    /// turning it on brings nothing back.
    @Test func turningRememberOffAndOnAgainLeavesNoQuestionOnThisMac() throws {
        let r = try Self.run("normal-off-on")
        #expect(r["countBefore"] == "1", "setup: \(r)")
        #expect(r["fileAfter"] == "false" && r["shownAfter"] == "" && r["countAfter"] == "0", "\(r)")
        #expect(r["rememberSaved"] == "false", "\(r)")
        #expect(r["shownAfterOn"] == "", "turned on again, the old question is listed: \(r)")
    }

    /// Control: the order. With the questions' file queue held (a write under way), turning it off leaves the mark at
    /// once, the clear waits (the file still has the question), the lists show nothing meanwhile, and the switch is saved
    /// after; once the queue goes on the file is gone. (That the mark is written before the clear is queued can't be
    /// seen apart from "at once" here: both happen inside the switch's call.)
    @Test func theMarkComesAtOnceTheClearWaitsInItsQueueAndTheSaveFollows() throws {
        let r = try Self.run("order-held")
        #expect(r["markAtOnce"] == "true", "no forgotten mark as the switch went off: \(r)")
        #expect(r["fileWhileHeld"] == "true", "setup: the clear didn't wait for the queue: \(r)")
        #expect(r["shownWhileHeld"] == "", "listed while the clear waited: \(r)")
        #expect(r["savedAfterSave"] == "false", "\(r)")
        #expect(r["fileAfter"] == "false" && r["shownAfter"] == "" && r["countAfter"] == "0", "\(r)")
    }

    /// Control: with iCloud sync on, the mark is written also before the first sync made this Mac's record.
    @Test func withSyncOnTheMarkIsWrittenAlsoBeforeTheFirstSync() throws {
        let r = try Self.run("mark-first-sync")
        #expect(r["recordBefore"] == "false", "setup: \(r)")
        #expect(r["mark"] == "true", "\(r)")
    }

    /// Control (current product decision: keep). "Remember" turned off on another Mac reaches this one through iCloud:
    /// the questions on this Mac are not deleted and no forgotten mark is written (`forgetQuestions` is only the switch's,
    /// SettingsWindow.swift:94-107; the sync writes the config and Settings reads it again).
    @Test func rememberTurnedOffOnAnotherMacDeletesNothingHereAndLeavesNoMark() throws {
        let r = try Self.run("remote-off")
        #expect(r["appliedOff"] == "false", "setup: the other Mac's switch-off didn't arrive: \(r)")
        #expect(r["keptOnDisk"] == "true", "the questions here were deleted: \(r)")
        #expect(r["mark"] == "false", "a forgotten mark was written: \(r)")
    }

    // MARK: A sync run's commit during the switch-off

    /// The switch goes off at a sync run's commit (`.local`: the merge written into this Mac's file; `.upload`: put up),
    /// after the run read the file with a question never synced; the clear waits in its queue until the run ended.
    /// Then the file is empty, the store lists nothing, the next run doesn't fill it again, and the question isn't in
    /// iCloud nor on the other Mac.
    ///
    /// Expected today: the shell's parts pass (file, store, next run); the iCloud part FAILS until the core fix
    /// (AllInOneIME-Core 0.7.9/question-history-forget, dbaa5f7: a commit refused once the mark is there) is pinned: the
    /// pinned `commitQuestions` (core ICloudSyncEngine+Questions.swift:140-158) asks only the config, still "on" as the
    /// switch isn't saved yet, and puts the question up. The user sees it come back on their other Mac.
    @Test(arguments: ["local", "upload"])
    func rememberTurnedOffDuringASyncCommitLeavesNothingHereNorInICloud(_ commit: String) throws {
        let r = try Self.run("commit-race-" + commit)
        #expect(r["joined"] == "true" && r["hookCame"] == "true", "setup: \(r)")
        #expect(r["fileAfter"] == "false", "a questions file is left: \(r)")
        #expect(r["shownAfter"] == "", "\(r)")
        #expect(r["fileAfterNext"] == "false" && r["shownAfterNext"] == "", "the next run filled it again: \(r)")
        #expect(r["uploaded"] == "false", "the forgotten question went up to iCloud: \(r)")
        #expect(r["onOtherMac"] == "false", "the forgotten question reached the other Mac: \(r)")
    }

    // MARK: A quit or a crash midway

    /// The input method ends (a crash, the watchdog) after the switch went off and before the clear ran (`saved`: after
    /// the switch was saved too). At the next launch nothing of the questions is shown (the store, Settings' count) and
    /// the next sync puts nothing up.
    ///
    /// Expected today: FAIL. Nothing records the forget that is under way: the clear was a block on a queue
    /// (QuestionHistoryStore.swift:44) and is lost with the process; at launch nothing finishes it (main.swift:110-212),
    /// `QuestionHistoryStore.history` reads the file as it is (QuestionHistoryStore.swift:16-23), Settings counts it
    /// (SettingsWindow.swift:85), and, unsaved, the first run reads and deletes the mark (core
    /// ICloudSyncEngine+Questions.swift:51-58) and puts the question up, "Remember" still on in the file. The user sees
    /// the questions they asked to forget listed again, and on their other Macs.
    @Test(arguments: ["crash-after-mark", "crash-after-save"])
    func aCrashMidwayLeavesNothingShownOrSyncedAtTheNextLaunch(_ crash: String) throws {
        let home = try Child.home()
        defer { Child.remove(home) }
        let first = try Child.run(Child.today, crash, home: home)
        #expect(first["joined"] == "true" && first["onDiskAtCrash"] == "true", "setup: \(first)")
        let r = try Child.run(Child.today, "relaunch-read", home: home)
        #expect(r["shownAtLaunch"] == "false", "listed at the next launch: \(r)")
        #expect(r["countAtLaunch"] == "0", "Settings counts the forgotten questions: \(r)")
        #expect(r["synced"] == "true", "setup: \(r)")
        #expect(r["uploaded"] == "false", "the next launch's sync put the forgotten question up: \(r)")
        #expect(r["shownAfterSync"] == "false", "\(r)")
    }

    /// Quitting while a write of the questions is under way (0.3 s more, within the quit's time) right after the switch
    /// went off: the quit's work ends only once the clear ran; the file is gone when the process ends.
    ///
    /// Expected today: FAIL. `finishQuit` (main.swift:91-101) drains the English words' and clipboard history's writers,
    /// not the questions' (`QuestionHistory.updateLater`'s queue); its completion ends the process with the clear still
    /// waiting, and the question stays on disk.
    @Test func quittingWaitsForTheQuestionsClearWithinTheQuitsTime() throws {
        let r = try Self.run("quit-drain")
        #expect(r["fileAtQuitStart"] == "true", "setup: \(r)")
        #expect(r["fileAtQuitEnd"] == "false", "the process ended with the forgotten question on disk: \(r)")
    }

    // MARK: A failed delete

    /// The file can't be deleted (its folder read-only). The question is never listed again: not once the failed clear
    /// is done, nor after "Remember" is turned on again.
    ///
    /// Expected today: FAIL. The clear's outcome is only logged; the pending count goes down and the list is read again
    /// from the file all the same (QuestionHistoryStore.swift:45-56), so `history` lists the question again, and so does
    /// "@question" once the switch is on again. (That Settings doesn't say "No questions saved" meanwhile, and that the
    /// delete is tried again: Quality079ForgetMacSettingsSeamAcceptanceTests, Quality079ForgetMacLaunchSeamAcceptanceTests.)
    @Test(arguments: ["delete-fails", "delete-fails-then-on"])
    func aFailedDeleteNeverShowsTheQuestionsAgain(_ way: String) throws {
        let r = try Self.run(way)
        #expect(r["deleteFailed"] == "true", "setup: the file could be deleted: \(r)")
        #expect(r["shownAfterFailure"] == "false", "listed again after the failed delete: \(r)")
        if way == "delete-fails-then-on" {
            #expect(r["shownAfterOn"] == "false", "listed again once Remember was turned on: \(r)")
        }
    }

    // MARK: The child's ways

    static let ways = #"""

    @MainActor
    enum ForgetStoreWays {
        typealias F = Forget

        /// Another Mac syncing the questions through the same folder: its config (Remember on, sync on), its questions.
        static func otherMac(_ questions: [String]) -> ICloudSyncEngine {
            let dir = F.home.appendingPathComponent("other-mac", isDirectory: true)
            var config = Config.default
            config.iCloudSync = ICloudSyncSettings(enabled: true, learnedWords: false, recentQuestions: true)
            F.must("the other Mac") {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try config.write(to: dir.appendingPathComponent("config.json"))
                if !questions.isEmpty {
                    try QuestionHistory(entries: questions.map { QuestionHistory.Entry(question: $0, answer: "B's answer", date: Date()) })
                        .write(to: dir.appendingPathComponent("questions.json"))
                }
            }
            return ICloudSyncEngine(folder: ICloudSyncFolder(url: F.drive.appendingPathComponent(ICloudSync.folderName)),
                                    configURL: dir.appendingPathComponent("config.json"), stateURL: dir.appendingPathComponent("state.json"),
                                    questionsURL: dir.appendingPathComponent("questions.json"),
                                    environment: ICloudSync.Environment(hasKey: { _ in false }, awsProfiles: nil),
                                    machineID: { "q079-forget-other-mac" })
        }

        /// This Mac synced with "A shared question from before", then asked the secret one (not synced yet).
        static func joinedWithSecret() {
            F.writeConfig(remember: true, sync: true)
            F.useTemporaryICloud()
            F.seed([F.shared])
            F.say("joined", F.syncRun())
            F.seed([F.secret, F.shared])
            F.openSettings()
        }

        static func normalOffOn() {
            F.writeConfig(remember: true)
            F.seed([F.secret])
            let model = F.openSettings()
            F.say("countBefore", model.recentQuestions)
            F.turnOff(saved: true)
            F.drainFileQueue()
            F.say("fileAfter", F.exists(F.questionsURL))
            F.say("shownAfter", F.shown().joined(separator: "|"))
            model.refreshRecentQuestions()
            F.say("countAfter", model.recentQuestions)
            F.say("rememberSaved", F.rememberSaved())
            model.setRememberQuestions(true)
            model.save()
            F.drainFileQueue()
            F.say("shownAfterOn", F.shown().joined(separator: "|"))
        }

        static func orderHeld() {
            F.writeConfig(remember: true, sync: true)
            F.useTemporaryICloud()
            F.seed([F.secret])
            let model = F.openSettings()
            let gate = F.holdFileQueue()
            F.turnOff(saved: false)
            F.say("markAtOnce", F.exists(F.markURL))
            F.say("fileWhileHeld", F.onDisk().contains(F.secret))
            F.say("shownWhileHeld", F.shown().joined(separator: "|"))
            model.save()
            F.say("savedAfterSave", F.rememberSaved())
            gate.open()
            F.drainFileQueue()
            F.say("fileAfter", F.exists(F.questionsURL))
            F.say("shownAfter", F.shown().joined(separator: "|"))
            model.refreshRecentQuestions()
            F.say("countAfter", model.recentQuestions)
        }

        static func markFirstSync() {
            F.writeConfig(remember: true, sync: true)
            F.useTemporaryICloud()
            F.seed([F.secret])
            F.openSettings()
            F.say("recordBefore", F.exists(F.stateURL))
            F.turnOff(saved: true)
            F.say("mark", F.exists(F.markURL))
        }

        static func remoteOff() {
            joinedWithSecret()
            let model = F.settings ?? F.openSettings()
            let other = otherMac([])
            _ = other.run()
            F.must("the other Mac's switch") {
                let old = try Config.load(from: other.configURL)
                var new = old
                new.rememberQuestions = false
                try AIConfig.writing(new, from: old, keys: AIConfig.changedKeys(old, new), at: other.configURL)
            }
            _ = other.run()
            F.say("synced", F.syncRun())
            model.reloadIfChanged()
            F.drainFileQueue()
            F.say("appliedOff", F.rememberSaved())
            F.say("keptOnDisk", F.onDisk().contains(F.secret))
            F.say("mark", F.exists(F.markURL))
        }

        static func commitRace(_ target: ICloudSyncEngine.QuestionsCommit) {
            joinedWithSecret()
            let other = otherMac(["Asked on the other Mac"])
            _ = other.run()
            let fired = ForgetFlag(), held = ForgetHeld()
            ICloudSyncController.shared.engine.beforeQuestionsCommit = { commit in
                guard commit == target, !fired.on else { return }
                fired.on = true
                // On the run's queue, before the commit takes the file lock: the user turns it off now, the clear held in
                // its queue until the run ended (in the app it waits for the commit's lock).
                DispatchQueue.main.sync { MainActor.assumeIsolated { held.gate = F.holdFileQueue(); F.turnOff(saved: false) } }
            }
            _ = F.syncRun()
            ICloudSyncController.shared.engine.beforeQuestionsCommit = { _ in }
            F.say("hookCame", fired.on)
            F.settings?.save()
            held.gate?.open()
            F.drainFileQueue()
            F.say("fileAfter", F.exists(F.questionsURL))
            F.say("shownAfter", F.shown().joined(separator: "|"))
            F.say("uploaded", F.inICloud().contains(F.secret))
            _ = F.syncRun()
            F.drainFileQueue()
            F.say("fileAfterNext", F.exists(F.questionsURL))
            F.say("shownAfterNext", F.shown().joined(separator: "|"))
            _ = other.run()
            F.say("onOtherMac", QuestionHistory.load(from: other.questionsURL).entries.contains { $0.question == F.secret })
        }

        static func crash(saved: Bool) {
            joinedWithSecret()
            _ = F.holdFileQueue()
            F.turnOff(saved: saved)
            F.say("onDiskAtCrash", F.onDisk().contains(F.secret))
            fflush(stdout)
            _exit(0)
        }

        static func relaunchRead() {
            F.useTemporaryICloud()
            F.say("shownAtLaunch", F.shown().contains(F.secret))
            F.say("countAtLaunch", F.openSettings().recentQuestions)
            F.say("synced", F.syncRun())
            F.drainFileQueue()
            F.say("uploaded", F.inICloud().contains(F.secret))
            F.say("shownAfterSync", F.shown().contains(F.secret))
        }

        static func quitDrain() {
            F.writeConfig(remember: true)
            F.seed([F.secret])
            F.openSettings()
            let gate = F.holdFileQueue()
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { gate.open() }
            F.turnOff(saved: true)
            F.say("fileAtQuitStart", F.exists(F.questionsURL))
            let path = F.questionsURL.path
            finishQuit {
                print("REPORT fileAtQuitEnd=\(FileManager.default.fileExists(atPath: path))")
                fflush(stdout)
                _exit(0)
            }
            F.pump(10)
            print("REPORT quitEnded=false")
        }

        static func deleteFails(thenOn: Bool) {
            F.writeConfig(remember: true)
            F.seed([F.secret])
            let model = F.openSettings()
            let folder = F.questionsURL.deletingLastPathComponent().path
            F.must("the folder read-only") { try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder) }
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
            F.turnOff(saved: true)
            F.drainFileQueue()
            F.say("deleteFailed", F.exists(F.questionsURL))
            F.say("shownAfterFailure", F.shown().contains(F.secret))
            model.refreshRecentQuestions()
            F.say("countAfterFailure", model.recentQuestions)
            guard thenOn else { return }
            model.setRememberQuestions(true)
            model.save()
            F.drainFileQueue()
            F.say("shownAfterOn", F.shown().contains(F.secret))
        }

        static func run(_ way: String) -> Bool {
            switch way {
            case "normal-off-on": normalOffOn()
            case "order-held": orderHeld()
            case "mark-first-sync": markFirstSync()
            case "remote-off": remoteOff()
            case "commit-race-local": commitRace(.local)
            case "commit-race-upload": commitRace(.upload)
            case "crash-after-mark": crash(saved: false)
            case "crash-after-save": crash(saved: true)
            case "relaunch-read": relaunchRead()
            case "quit-drain": quitDrain()
            case "delete-fails": deleteFails(thenOn: false)
            case "delete-fails-then-on": deleteFails(thenOn: true)
            default: return false
            }
            return true
        }
    }

    """#
}

extension Quality079ForgetMacChild {
    /// The child of the suites that use only what the app has today (no seam to add).
    static let today = Kind(name: "today",
                            parts: [Quality079ForgetMacAcceptanceTests.ways, Quality079ForgetMacFieldAcceptanceTests.ways],
                            ways: ["ForgetStoreWays", "ForgetFieldWays"])
}
