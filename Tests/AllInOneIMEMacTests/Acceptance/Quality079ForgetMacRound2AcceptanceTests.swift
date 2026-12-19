import Foundation
import Testing

/// Quality review 0.7.9, privacy, round 2: an adversarial review of "Remember recent questions turned off forgets them
/// for good" (e489a5ed: QuestionHistoryStore.swift, `finishForgetAtLaunch`, the record `recent-questions-forgetting`
/// beside the config file). Decided:
/// - Remember turned on again is not undone by a later launch. When the forget's record is still there at a launch (its
///   delete failed, or a quit or a crash came while it was queued) and the user turned Remember on again since, the
///   launch leaves Remember on in the config and keeps the questions asked after it was on again (those in the file, and
///   the next one asked); the ones forgotten before (dated before the record) stay forgotten: deleted, never listed.
/// - When Remember wasn't turned on again, the launch finishes the forget as before: Quality079ForgetMacLaunchSeam…
///   (`crash-after-mark` there is the same config file, Remember on in it, with no turning on again: the launch saves it
///   off), kept as they are.
///
/// The first process is this file's child (`round2`) in a home of the test's; the launches again are the same child in
/// the same home, each calling `QuestionHistoryStore.finishForgetAtLaunch()` first, as `runServer` does (main.swift:200).
@Suite(.serialized)
struct Quality079ForgetMacRound2AcceptanceTests {
    typealias Child = Quality079ForgetMacChild

    /// The user turns Remember off, then on again in Settings (the window saves it on), and the forget isn't done when
    /// the input method ends. `failed-delete`: the delete fails (the questions' folder read-only), and fails again when
    /// Remember is turned on; then the folder is writable again and the input method quits. `queued-crash`: the delete
    /// waits in the questions' file queue (a write under way) while Remember goes off and on again; then the input method
    /// ends there (a crash). In both, a question asked a moment after Remember was on again is in the questions file
    /// beside the forgotten one.
    ///
    /// Launched again: Remember is still on in the config; the question asked after is kept and listed; the forgotten
    /// one is gone from the file and not listed; the next question asked is kept as the input method keeps one
    /// (`SessionServices.mac.recordQuestion`: Remember on in the config as it parses now). Launched once more: the same.
    ///
    /// Expected today: FAIL. The record stays as the switch-off wrote it: `rememberTurnedOn` (QuestionHistoryStore.swift:
    /// 165-171) only marks the switch settled in this process, and the record goes only once the delete is done
    /// (`finishIfDone`, :231-238). At the next launch `finishForgetAtLaunch` (:146-153) finds it and does the whole forget
    /// again, `begin(savingSwitch: true)`: "Remember" saved off in the config file (`saveSwitchOff`, :257-270) and the
    /// whole questions file emptied (`delete`, :198-214), the question asked after Remember was on again with it; the
    /// next question isn't kept (Remember is off). The user's "on" is undone without a word, and stays undone.
    @Test(arguments: ["failed-delete", "queued-crash"])
    func rememberTurnedOnAgainIsNotUndoneByTheNextLaunch(_ how: String) throws {
        let home = try Child.home()
        defer { Child.remove(home) }
        let first = try Child.run(Child.round2, "on-again-" + how, home: home)
        #expect(first["rememberSavedOn"] == "true" && first["oldStillOnDisk"] == "true" && first["afterOnDisk"] == "true",
                "setup: \(first)")
        let r = try Child.run(Child.round2, "launch-after-on", home: home)
        #expect(r["rememberBefore"] == "true", "setup: \(r)")
        #expect(r["rememberAfterLaunch"] == "true", "the launch turned Remember off again after the user turned it on: \(r)")
        #expect(r["afterKept"] == "true", "the launch deleted the question asked after Remember was on again: \(r)")
        #expect(r["afterShown"] == "true", "the question asked after Remember was on again isn't listed: \(r)")
        #expect(r["oldGone"] == "true" && r["oldShown"] == "false", "the question forgotten before is still there: \(r)")
        #expect(r["nextKept"] == "true", "the next question asked, Remember on, isn't kept: \(r)")
        let again = try Child.run(Child.round2, "launch-again", home: home)
        #expect(again["remember"] == "true", "a later launch has Remember off: \(again)")
        #expect(again["afterShown"] == "true" && again["nextShown"] == "true",
                "a later launch lost questions asked with Remember on: \(again)")
        #expect(again["oldShown"] == "false", "\(again)")
    }

    // MARK: The child's ways

    static let ways = #"""

    @MainActor
    enum ForgetRound2Ways {
        typealias F = Forget
        static let afterOn = "Asked by Alex Chen after Remember was on again"
        static let next = "Asked by Alex Chen after the launch"

        /// Remember turned off with the delete failing (the questions' folder read-only), turned on again and saved (the
        /// delete tried again fails too), the folder writable again; then the process ends as a quit does.
        static func onAgainAfterFailedDelete() {
            F.writeConfig(remember: true)
            F.seed([F.secret])
            let model = F.openSettings()
            let folder = F.questionsURL.deletingLastPathComponent().path
            F.must("the folder read-only") { try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder) }
            F.turnOff(saved: true)
            F.drainFileQueue()
            model.setRememberQuestions(true)
            model.save()
            F.drainFileQueue()
            F.say("rememberSavedOn", F.rememberSaved())
            F.say("oldStillOnDisk", F.onDisk().contains(F.secret))
            F.say("recordLeft", F.exists(QuestionHistoryStore.forgetRecordURL))
            F.must("the folder writable again") { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
            askedAfterOn()
        }

        /// Remember turned off with the delete waiting in the questions' file queue (a write under way), turned on again
        /// and saved; then the process ends at once (a crash), the delete never run.
        static func onAgainWhileQueuedThenCrash() {
            F.writeConfig(remember: true)
            F.seed([F.secret])
            let model = F.openSettings()
            _ = F.holdFileQueue()
            F.turnOff(saved: true)
            model.setRememberQuestions(true)
            model.save()
            F.say("rememberSavedOn", F.rememberSaved())
            F.say("oldStillOnDisk", F.onDisk().contains(F.secret))
            F.say("recordLeft", F.exists(QuestionHistoryStore.forgetRecordURL))
            askedAfterOn()
            fflush(stdout)
            _exit(0)
        }

        /// A question asked a moment after Remember was on again (over a second: the file keeps whole seconds), in the
        /// questions file beside the forgotten one. Written there directly: today's store keeps none while the forget
        /// isn't done; it stands for what a store keeping questions again, Remember on, would have written.
        static func askedAfterOn() {
            F.pump(1.2)
            let asked = QuestionHistory.Entry(question: afterOn, answer: "An answer from after", date: Date())
            F.must("the question asked after") {
                try QuestionHistory(entries: [asked] + QuestionHistory.load(from: F.questionsURL).entries).write(to: F.questionsURL)
            }
            F.say("afterOnDisk", F.onDisk().contains(afterOn))
        }

        /// The input method launched again: a forget left under way looked at first (`finishForgetAtLaunch`, as
        /// `runServer` does), then the next question asked, kept as the input method keeps one.
        static func launchAfterOn() {
            F.useTemporaryICloud()
            F.say("rememberBefore", F.rememberSaved())
            QuestionHistoryStore.finishForgetAtLaunch()
            F.say("oldGone", F.pump(10) { !F.onDisk().contains(F.secret) })
            F.drainFileQueue()
            F.pump(3) { F.shown().contains(afterOn) }
            F.drainFileQueue()
            F.say("rememberAfterLaunch", F.rememberSaved())
            F.say("afterKept", F.onDisk().contains(afterOn))
            let shown = F.shown()
            F.say("afterShown", shown.contains(afterOn))
            F.say("oldShown", shown.contains(F.secret))
            SessionServices.mac.recordQuestion(QuestionHistory.Entry(question: next, answer: "An answer", date: Date()))
            F.say("nextKept", F.pump(3) { F.onDisk().contains(next) })
        }

        /// Launched once more: nothing of it undone.
        static func launchAgain() {
            F.useTemporaryICloud()
            QuestionHistoryStore.finishForgetAtLaunch()
            F.drainFileQueue()
            F.pump(3) { F.shown().contains(afterOn) && F.shown().contains(next) }
            F.drainFileQueue()
            F.say("remember", F.rememberSaved())
            let shown = F.shown()
            F.say("afterShown", shown.contains(afterOn))
            F.say("nextShown", shown.contains(next))
            F.say("oldShown", shown.contains(F.secret))
        }

        static func run(_ way: String) -> Bool {
            switch way {
            case "on-again-failed-delete": onAgainAfterFailedDelete()
            case "on-again-queued-crash": onAgainWhileQueuedThenCrash()
            case "launch-after-on": launchAfterOn()
            case "launch-again": launchAgain()
            default: return false
            }
            return true
        }
    }

    """#
}

/// Quality review 0.7.9, privacy, round 2: the self-test never reads or writes the user's config, sync record or recent
/// questions, also while a forget of the user's questions is under way (its record beside the user's config).
///
/// Through SelfTest.run's own setup as SelfTest.swift has it, with no seam: its lines after its waits for another
/// self-test and a locked screen (`endIfScreenLocked()`) up to its first wait for secure input (`_ = secureInputGoes()`)
/// are compiled into the child as a function of `SelfTest` (`Quality079ForgetMacChild.selfTestSetup`), the way the
/// children take main.swift up to its dispatch; nothing else of the self-test runs (no field, window or key). The child's
/// home stands for the user's: its config folder and the app's data folder are "the user's".
@Suite(.serialized)
struct Quality079ForgetMacRound2SelfTestAcceptanceTests {
    typealias Child = Quality079ForgetMacChild

    /// The input method ended midway through turning Remember off (iCloud sync on; the delete queued, the switch not
    /// saved: its record left beside the config, the questions still on disk); the self-test starts. Its setup changes
    /// nothing in the user's config folder nor in the app's data folder: the config (Remember as it was), the sync's
    /// mark, the record (the input method finishes that forget at its own launch), the questions. Its own list of
    /// questions starts empty, and its config is its own.
    ///
    /// Expected today: FAIL. SelfTest.run (SelfTest.swift:2606-2615) points the questions at its own file and clears it
    /// (`QuestionHistoryStore.clear()`) before `useOwnConfig`: the clear reads `history`, whose `forgetUnderWay`
    /// (QuestionHistoryStore.swift:110-113) runs `finishForgetAtLaunch` once, on the main thread, while
    /// `Config.defaultURL` is still the user's. It finds the user's record and finishes that forget in the self-test's
    /// process: the sync's mark written again in the user's sync folder (`questionsForgotten`,
    /// ICloudSyncController.swift:399-421, the user's engine, sync on in the user's config) and "Remember" saved off in
    /// the user's config file (`saveSwitchOff`, QuestionHistoryStore.swift:257-270).
    @Test func theSelfTestTouchesNothingOfTheUsersWhileTheirForgetIsUnderWay() throws {
        let home = try Child.home()
        defer { Child.remove(home) }
        let first = try Child.run(Child.round2SelfTest, "user-forget-cut-short", home: home)
        #expect(first["recordLeft"] == "true" && first["onDiskAtCrash"] == "true", "setup: \(first)")
        let r = try Child.run(Child.round2SelfTest, "self-test-starts", home: home)
        #expect(r["sliced"] == "true", "SelfTest.run's setup wasn't found in SelfTest.swift (see selfTestSetup): \(r)")
        #expect(r["recordBefore"] == "true", "setup: \(r)")
        #expect(r["usersConfigSame"] == "true", "the self-test wrote the user's config: \(r)")
        #expect(r["usersMarkSame"] == "true", "the self-test wrote the user's sync mark: \(r)")
        #expect(r["usersChanged"] == "", "the self-test changed the user's files: \(r)")
        #expect(r["ownListEmpty"] == "true" && r["ownConfig"] == "true", "\(r)")
    }

    /// Control: with no forget under way, the self-test's setup changes nothing of the user's either, its own list starts
    /// empty (a question a run before left in its file cleared), and its config is its own.
    @Test func withNoForgetUnderWayTheSelfTestTouchesNothingOfTheUsers() throws {
        let r = try Child.run(Child.round2SelfTest, "self-test-starts-plain")
        #expect(r["sliced"] == "true", "SelfTest.run's setup wasn't found in SelfTest.swift (see selfTestSetup): \(r)")
        #expect(r["usersChanged"] == "", "the self-test changed the user's files: \(r)")
        #expect(r["ownListEmpty"] == "true" && r["ownConfig"] == "true", "\(r)")
    }

    // MARK: The child's ways

    static let ways = #"""

    @MainActor
    enum ForgetRound2SelfTestWays {
        typealias F = Forget
        static let stale = "A question a self-test run before left"

        /// The user's: Remember on, iCloud sync on, a question kept; Remember turned off in Settings with the delete
        /// waiting in the questions' file queue (a write under way) and the switch not saved yet; then the input method
        /// ends at once (a crash).
        static func userForgetCutShort() {
            F.writeConfig(remember: true, sync: true)
            F.seed([F.secret])
            F.openSettings()
            _ = F.holdFileQueue()
            F.turnOff(saved: false)
            F.say("recordLeft", F.exists(QuestionHistoryStore.forgetRecordURL))
            F.say("onDiskAtCrash", F.onDisk().contains(F.secret))
            fflush(stdout)
            _exit(0)
        }

        /// A file's key in `usersFiles`: its path with the links in it followed (the home may be behind /var's).
        static func key(_ url: URL) -> String { url.resolvingSymlinksInPath().path }

        /// Every file in the user's config folder and in the app's data folder (the recent questions, the sync record and
        /// its mark), by path: what the self-test must leave as it is.
        static func usersFiles() -> [String: Data] {
            let fm = FileManager.default
            var files: [String: Data] = [:]
            for folder in [Config.userURL.deletingLastPathComponent(), QuestionHistory.defaultURL.deletingLastPathComponent()] {
                guard let all = fm.enumerator(at: folder, includingPropertiesForKeys: nil) else { continue }
                for case let url as URL in all {
                    var isFolder: ObjCBool = false
                    guard fm.fileExists(atPath: url.path, isDirectory: &isFolder), !isFolder.boolValue else { continue }
                    files[key(url)] = (try? Data(contentsOf: url)) ?? Data()
                }
            }
            return files
        }

        /// The self-test starts: its setup as SelfTest.run has it, in a folder of its own where a run before left a
        /// question; then whatever it set going is given its time.
        static func selfTestStarts() {
            let config = Config.userURL
            let record = QuestionHistoryStore.forgetRecordURL  // beside the user's config: Config.defaultURL is still theirs
            let mark = ICloudSync.State.defaultURL.deletingLastPathComponent().appendingPathComponent("questions-forgotten")
            F.say("recordBefore", F.exists(record))
            let before = usersFiles()
            let snapshot = F.home.appendingPathComponent("selftest-snapshot", isDirectory: true)
            F.must("a question left by a self-test run before") {
                try FileManager.default.createDirectory(at: snapshot, withIntermediateDirectories: true)
                try QuestionHistory(entries: [QuestionHistory.Entry(question: stale, answer: "An answer", date: Date().addingTimeInterval(-600))])
                    .write(to: snapshot.appendingPathComponent("recent-questions.json"))
            }
            F.say("sliced", SelfTest.q079SelfTestSetup(snapshotDirectory: snapshot))
            F.pump(3) { usersFiles() != before }
            F.drainFileQueue()
            F.pump(0.3)
            let after = usersFiles()
            let changed = Set(before.keys).union(after.keys).filter { before[$0] != after[$0] }.sorted()
            F.say("usersChanged", changed.map { $0.replacingOccurrences(of: key(F.home), with: "~") }.joined(separator: "|"))
            F.say("usersConfigSame", before[key(config)] != nil && after[key(config)] == before[key(config)])
            F.say("usersMarkSame", after[key(mark)] == before[key(mark)])
            F.say("recordAfter", F.exists(record))
            F.say("ownListEmpty", F.shown().isEmpty)
            F.say("ownConfig", Config.defaultURL.standardizedFileURL.path.hasPrefix(snapshot.standardizedFileURL.path + "/"))
        }

        static func run(_ way: String) -> Bool {
            switch way {
            case "user-forget-cut-short": userForgetCutShort()
            case "self-test-starts": selfTestStarts()
            case "self-test-starts-plain":
                F.writeConfig(remember: true, sync: true)
                F.seed([F.secret])
                selfTestStarts()
            default: return false
            }
            return true
        }
    }

    """#
}

extension Quality079ForgetMacChild {
    /// The child of Quality079ForgetMacRound2AcceptanceTests (uses only what the app has: `finishForgetAtLaunch`,
    /// `forgetRecordURL`, `SessionServices.mac`).
    static let round2 = Kind(name: "round2", parts: [Quality079ForgetMacRound2AcceptanceTests.ways], ways: ["ForgetRound2Ways"])

    /// The child of Quality079ForgetMacRound2SelfTestAcceptanceTests: its ways and SelfTest.run's setup.
    static let round2SelfTest = Kind(name: "round2-selftest",
                                     parts: [Quality079ForgetMacRound2SelfTestAcceptanceTests.ways, selfTestSetup],
                                     ways: ["ForgetRound2SelfTestWays"])

    /// `SelfTest.q079SelfTestSetup(snapshotDirectory:)`: the lines of `SelfTest.run(snapshotDirectory:…)` (SelfTest.swift)
    /// after its last wait before its setup (`endIfScreenLocked()`: another self-test, a locked screen) up to its first
    /// wait for secure input (`_ = secureInputGoes()`), in their order, with `run`'s other arguments as `make selftest`
    /// passes them (none); it says false when those lines aren't found.
    static var selfTestSetup: String {
        let file = repository.appendingPathComponent("Sources/AllInOneIME/SelfTest.swift")
        var body = "        return false"
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            let lines = text.components(separatedBy: "\n")
            if let run = lines.firstIndex(where: { $0.contains("static func run(snapshotDirectory:") }),
               let from = lines[run...].firstIndex(where: { $0.contains("endIfScreenLocked()") }),
               let to = lines[from...].firstIndex(where: { $0.contains("_ = secureInputGoes()") }) {
                body = lines[(from + 1)..<to].joined(separator: "\n") + "\n        return true"
            }
        }
        return """

        extension SelfTest {
            static func q079SelfTestSetup(snapshotDirectory: URL) -> Bool {
                let (typingLagOnly, autocompleteOnly, settingsOnly) = (false, false, false)
                let (suggestionsOnly, clipboardOnly, aiCommandsOnly) = (false, false, false)
                _ = (typingLagOnly, autocompleteOnly, settingsOnly, suggestionsOnly, clipboardOnly, aiCommandsOnly)
        \(body)
            }
        }

        """
    }
}
