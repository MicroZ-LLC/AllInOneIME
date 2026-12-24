import Foundation
import Testing

@Suite(.serialized)
struct Quality079ForgetMacAcceptanceTests {
    typealias Child = Quality079ForgetMacChild
    static func run(_ way: String) throws -> [String: String] { try Child.run(Child.today, way) }

    @Test func turningRememberOffAndOnAgainLeavesNoQuestionOnThisMac() throws {
        let r = try Self.run("normal-off-on")
        #expect(r["countBefore"] == "1", "setup: \(r)")
        #expect(r["fileAfter"] == "false" && r["shownAfter"] == "" && r["countAfter"] == "0", "\(r)")
        #expect(r["rememberSaved"] == "false", "\(r)")
        #expect(r["shownAfterOn"] == "", "turned on again, the old question is listed: \(r)")
    }

    @Test func theMarkComesAtOnceTheClearWaitsInItsQueueAndTheSaveFollows() throws {
        let r = try Self.run("order-held")
        #expect(r["markAtOnce"] == "true", "no forgotten mark as the switch went off: \(r)")
        #expect(r["fileWhileHeld"] == "true", "setup: the clear didn't wait for the queue: \(r)")
        #expect(r["shownWhileHeld"] == "", "listed while the clear waited: \(r)")
        #expect(r["savedAfterSave"] == "false", "\(r)")
        #expect(r["fileAfter"] == "false" && r["shownAfter"] == "" && r["countAfter"] == "0", "\(r)")
    }

    @Test func withSyncOnTheMarkIsWrittenAlsoBeforeTheFirstSync() throws {
        let r = try Self.run("mark-first-sync")
        #expect(r["recordBefore"] == "false", "setup: \(r)")
        #expect(r["mark"] == "true", "\(r)")
    }

    @Test func rememberTurnedOffOnAnotherMacDeletesNothingHereAndLeavesNoMark() throws {
        let r = try Self.run("remote-off")
        #expect(r["appliedOff"] == "false", "setup: the other Mac's switch-off didn't arrive: \(r)")
        #expect(r["keptOnDisk"] == "true", "the questions here were deleted: \(r)")
        #expect(r["mark"] == "false", "a forgotten mark was written: \(r)")
    }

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

    @Test func quittingWaitsForTheQuestionsClearWithinTheQuitsTime() throws {
        let r = try Self.run("quit-drain")
        #expect(r["fileAtQuitStart"] == "true", "setup: \(r)")
        #expect(r["fileAtQuitEnd"] == "false", "the process ended with the forgotten question on disk: \(r)")
    }

    @Test(arguments: ["delete-fails", "delete-fails-then-on"])
    func aFailedDeleteNeverShowsTheQuestionsAgain(_ way: String) throws {
        let r = try Self.run(way)
        #expect(r["deleteFailed"] == "true", "setup: the file could be deleted: \(r)")
        #expect(r["shownAfterFailure"] == "false", "listed again after the failed delete: \(r)")
        if way == "delete-fails-then-on" {
            #expect(r["shownAfterOn"] == "false", "listed again once Remember was turned on: \(r)")
        }
    }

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
    static let today = Kind(name: "today",
                            parts: [Quality079ForgetMacAcceptanceTests.ways, Quality079ForgetMacFieldAcceptanceTests.ways],
                            ways: ["ForgetStoreWays", "ForgetFieldWays"])
}
