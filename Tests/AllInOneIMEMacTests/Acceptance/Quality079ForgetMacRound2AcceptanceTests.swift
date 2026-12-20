import Foundation
import Testing

@Suite(.serialized)
struct Quality079ForgetMacRound2AcceptanceTests {
    typealias Child = Quality079ForgetMacChild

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

@Suite(.serialized)
struct Quality079ForgetMacRound2SelfTestAcceptanceTests {
    typealias Child = Quality079ForgetMacChild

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

    @Test func withNoForgetUnderWayTheSelfTestTouchesNothingOfTheUsers() throws {
        let r = try Child.run(Child.round2SelfTest, "self-test-starts-plain")
        #expect(r["sliced"] == "true", "SelfTest.run's setup wasn't found in SelfTest.swift (see selfTestSetup): \(r)")
        #expect(r["usersChanged"] == "", "the self-test changed the user's files: \(r)")
        #expect(r["ownListEmpty"] == "true" && r["ownConfig"] == "true", "\(r)")
    }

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
    static let round2 = Kind(name: "round2", parts: [Quality079ForgetMacRound2AcceptanceTests.ways], ways: ["ForgetRound2Ways"])

    static let round2SelfTest = Kind(name: "round2-selftest",
                                     parts: [Quality079ForgetMacRound2SelfTestAcceptanceTests.ways, selfTestSetup],
                                     ways: ["ForgetRound2SelfTestWays"])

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
