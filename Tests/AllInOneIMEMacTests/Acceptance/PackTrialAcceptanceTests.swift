import Foundation
import Testing

struct PackTrialAcceptanceTests {
    private static let refusal = (chinese: "新版本在这台 Mac 上打不出字，继续用装着的版本",
                                  english: "The new version did not type on this Mac; the installed one stays in use")

    @Test func aPackThatDoesNotTypeGoesAwayAndIsNotTriedAgainButAHigherVersionIs() throws {
        let home = try PackSwitchChild.Home()
        let first = try home.run("bad-pack-by-itself")
        #expect(first["loads"] == "1.0.0 1.1.0 1.0.0", "Rime does not run the old pack again: \(first)")
        #expect(first["version"] == "1.0.0", "\(first)")
        #expect(first["state"] == "installed 1.0.0", "\(first)")
        #expect(first["told"] == "", "Settings was told of a version that never typed: \(first)")
        #expect(first["spare"] == "false", "\(first)")
        #expect(first["looksAtTheIndexAgain"] == "true", "the test never came to the second look: \(first)")
        #expect(first["downloads"] == "1", "the version that failed was tried again in this run: \(first)")
        #expect(first["trials"] == "1", "\(first)")

        let second = try home.run("after-a-bad-pack")
        #expect(second["looksAtTheIndexAgain"] == "true", "the test never came to the look after the start: \(second)")
        #expect(second["downloadsOfTheBadPack"] == "0", "the version that failed was tried again after a restart: \(second)")
        #expect(second["versionAfterTheStart"] == "1.0.0", "\(second)")
        #expect(second["stateWithAHigherVersion"] == "installed 1.2.0", "a higher version is not tried: \(second)")
        #expect(second["loads"] == "1.0.0 1.2.0", "\(second)")
    }

    @Test(arguments: ["zh", "en"]) func aClickOnAPackThatDoesNotTypeSaysSoAndKeepsTheOldPack(language: String) throws {
        let report = try PackSwitchChild.run("bad-pack-on-a-click-\(language)")
        let text = language == "zh" ? Self.refusal.chinese : Self.refusal.english
        #expect(report["state"] == "failed: \(text)", "\(report)")
        #expect(report["title"] == (language == "zh" ? "中文语言包没有更新成功" : "The Chinese language pack wasn't updated"), "\(report)")
        #expect(report["version"] == "1.0.0", "\(report)")
        #expect(report["loads"] == "1.0.0 1.1.0 1.0.0", "the old pack does not type again: \(report)")
        #expect(report["chineseCanBeTyped"] == "true", "\(report)")
        #expect(report["done"] == "0", "the click was answered as if the pack had gone in: \(report)")
        #expect(report["transfersAtTheEnd"] == "false", "\(report)")
    }

    @Test func aClickDuringTheTrialOfAPackThatDoesNotTypeEndsWithTheOldPackAndTheText() throws {
        let report = try PackSwitchChild.run("bad-pack-on-a-click-in-its-trial")
        #expect(report["state"] == "failed: \(Self.refusal.english)", "\(report)")
        #expect(report["version"] == "1.0.0", "\(report)")
        #expect(report["loads"].hasSuffix("1.1.0 1.0.0"), "the old pack does not type again: \(report)")
        #expect(report["done"] == "0", "\(report)")
        #expect(report["spare"] == "false", "\(report)")
        #expect(report["transfersAtTheEnd"] == "false", "\(report)")
    }

    @Test func aClickDoesNotWaitForQuiet() throws {
        let report = try PackSwitchChild.run("good-pack-on-a-click")
        #expect(report["state"] == "installed 1.1.0", "\(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "\(report)")
        #expect(report["done"] == "1", "\(report)")
        #expect(report["toldBeforeTheEnd"] == "downloading", "Settings was told of the new version before it had typed: \(report)")
        #expect(report.seconds("took") < 60, "the click waited for quiet: \(report)")
    }

    @Test func theTrialWaitsUntilRimeIsReady() throws {
        let report = try PackSwitchChild.run("rime-needs-a-while")
        #expect(report["versionWhileRimeLoads"] == "1.1.0", "\(report)")
        #expect(report["transfersWhileRimeLoads"] == "true", "\(report)")
        #expect(report["toldWhileRimeLoads"] == "", "\(report)")
        #expect(report["state"] == "installed 1.1.0", "a pack that types was sent away: \(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "\(report)")
    }

    @Test func aSessionThatDiesInTheTrialIsAskedAgain() throws {
        let report = try PackSwitchChild.run("the-session-dies")
        #expect(report["trials"] == "4", "three dead sessions, then the answer: \(report)")
        #expect(report["state"] == "installed 1.1.0", "a dead session counted as a pack that does not type: \(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "\(report)")
    }

    @Test func rimeThatIsNeverReadyEndsTheTrialAfterFiveMinutesAwake() throws {
        let report = try PackSwitchChild.run("rime-is-never-ready")
        #expect(report["versionAfter290Seconds"] == "1.1.0", "the trial gave up early: \(report)")
        #expect(report["transfersAfter290Seconds"] == "true", "\(report)")
        #expect(report.seconds("backAfter") >= 300, "\(report)")
        #expect(report.seconds("backAfter") <= 320, "\(report)")
        #expect(report["state"] == "installed 1.0.0", "\(report)")
        #expect(report["loads"] == "1.0.0 1.1.0 1.0.0", "\(report)")
    }

    @Test func theMacMaySleepInTheTrial() throws {
        let report = try PackSwitchChild.run("the-mac-sleeps")
        #expect(report["state"] == "installed 1.1.0", "the hour asleep ended the trial of a pack that types: \(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "\(report)")
    }

    static let scenes = (name: "Trials", swift: #"""
    import AllInOneIMECore
    import Foundation

    @MainActor
    enum Trials {
        static let all: [String: Scene] = [
            "bad-pack-by-itself": badPackByItself, "after-a-bad-pack": afterABadPack, "bad-pack-on-a-click-zh": { try await badPackOnAClick("zh") },
            "bad-pack-on-a-click-en": { try await badPackOnAClick("en") }, "good-pack-on-a-click": goodPackOnAClick,
            "bad-pack-on-a-click-in-its-trial": badPackOnAClickInItsTrial,
            "rime-needs-a-while": rimeNeedsAWhile, "the-session-dies": theSessionDies, "rime-is-never-ready": rimeIsNeverReady,
            "the-mac-sleeps": theMacSleeps,
        ]

        static func badPackByItself() async throws {
            try await theTrialBegins(types: false)
            try await Stage.theEnd()
            tellTheEnd()
            report("told", Stage.statesShown)
            report("spare", Stage.keeps("spare"))
            try Stage.sixHoursPass()
            try await lookAgain()
            report("downloads", ShelfProtocol.asked(Stage.archive))
            report("trials", Stage.rime.trials.filter { $0 == Stage.new }.count)
        }

        static func afterABadPack() async throws {
            Stage.packs.launch()
            User.isAway()
            try await Stage.pass(30)
            try await Stage.until("the index is read") { ShelfProtocol.asked(PackShelf.index) > 0 }
            try await Stage.theEnd()
            report("versionAfterTheStart", Stage.version)
            try Stage.sixHoursPass()
            try await lookAgain()
            report("downloadsOfTheBadPack", ShelfProtocol.asked(Stage.archive))
            try PackShelf.offer("1.2.0")
            Stage.packs.updateSilently()
            try await Stage.theEnd()
            report("stateWithAHigherVersion", Stage.state)
            report("loads", Stage.rime.loads.map(\.version).joined(separator: " "))
        }

        static func badPackOnAClick(_ language: String) async throws {
            UIText.choice = language
            try Stage.start(types: false)
            try await Stage.pass(10)
            var done = 0
            User.types()
            Stage.packs.download(Stage.pack) { done += 1 }
            try await Stage.theEnd()
            tellTheEnd()
            report("title", LanguagePackManager.failedTitle(Stage.pack, installed: Stage.packs.isInstalled(Stage.pack)))
            report("chineseCanBeTyped", Stage.packs.isUsable(.chinese))
            report("done", done)
            report("transfersAtTheEnd", Stage.packs.isTransferring)
        }

        static func badPackOnAClickInItsTrial() async throws {
            UIText.choice = "en"
            Stage.rime.readyAfter[Stage.new] = 60
            try await theTrialBegins(types: false)
            var done = 0
            Stage.packs.download(Stage.pack) { done += 1 }
            try await Stage.theEnd()
            tellTheEnd()
            report("spare", Stage.keeps("spare"))
            report("done", done)
            report("transfersAtTheEnd", Stage.packs.isTransferring)
        }

        static func goodPackOnAClick() async throws {
            try Stage.start()
            try await Stage.pass(10)
            var (done, told) = (0, "")
            User.types()
            let start = Stage.now
            Stage.packs.download(Stage.pack) { done += 1 }
            try await Stage.until("the new pack is on trial") { Stage.rime.loaded == Stage.new }
            try await Stage.calm()
            told = Stage.statesShown
            report("toldBeforeTheEnd", told)
            try await Stage.pass(until: "the click is answered", by: 1) { done > 0 }
            report("took", Stage.now - start)
            tellTheEnd()
            report("done", done)
        }

        static func rimeNeedsAWhile() async throws {
            Stage.rime.readyAfter[Stage.new] = 45
            try await theTrialBegins()
            try await Stage.pass(40, by: 1)
            report("versionWhileRimeLoads", Stage.version)
            report("transfersWhileRimeLoads", Stage.packs.isTransferring)
            report("toldWhileRimeLoads", Stage.statesShown)
            try await Stage.theEnd()
            tellTheEnd()
        }

        static func theSessionDies() async throws {
            Stage.rime.deadSessions[Stage.new] = 3
            try await theTrialBegins()
            try await Stage.theEnd()
            report("trials", Stage.rime.trials.filter { $0 == Stage.new }.count)
            tellTheEnd()
        }

        static func rimeIsNeverReady() async throws {
            Stage.rime.readyAfter[Stage.new] = .infinity
            try await theTrialBegins()
            let start = Stage.now
            try await Stage.pass(290)
            report("versionAfter290Seconds", Stage.version)
            report("transfersAfter290Seconds", Stage.packs.isTransferring)
            try await Stage.pass(20)
            try await Stage.until("the old pack is back") { Stage.rime.loaded == "1.0.0" }
            report("backAfter", (Stage.rime.loads.last?.at ?? 0) - start)
            try await Stage.theEnd()
            tellTheEnd()
        }

        static func theMacSleeps() async throws {
            Stage.rime.readyAfter[Stage.new] = 45
            try await theTrialBegins()
            try await Stage.pass(20)
            ChildClock.shared.closeTheLid(for: 3600)
            try await Stage.theEnd()
            tellTheEnd()
        }

        private static func theTrialBegins(types: Bool = true) async throws {
            try Stage.start(types: types)
            User.isAway()
            try await Stage.pass(30)
            try await Stage.until("the new pack is on trial") { Stage.rime.loaded == Stage.new }
            try await Stage.calm()
        }

        private static func tellTheEnd() {
            report("loads", Stage.rime.loads.map(\.version).joined(separator: " "))
            report("version", Stage.version)
            report("state", Stage.state)
        }

        private static func lookAgain() async throws {
            let asked = ShelfProtocol.asked(PackShelf.index)
            Stage.packs.updateSilently()
            try await Stage.theEnd()
            report("looksAtTheIndexAgain", ShelfProtocol.asked(PackShelf.index) > asked)
        }
    }
    """#)
}
