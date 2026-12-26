import Foundation
import Testing

struct ChineseCrashGuardAcceptanceTests {
    private static let isOff = "failed: Chinese crashed at start"

    private static func home(crashes: Int) throws -> PackSwitchChild.Home {
        let home = try PackSwitchChild.Home()
        let first = try home.run("chinese-starts")
        try #require(first["starts"] == "1.0.0 checks everything", "Rime did not start the first time: \(first)")
        for _ in 0..<crashes { _ = try home.run("chinese-crashes-at-start", endsKilled: true) }
        return home
    }

    private static func expectOn(_ report: PackSwitchChild.Report, starts: String, version: String = "1.0.0") {
        #expect(report["starts"] == starts, "\(report)")
        #expect(report["off"] == "false", "\(report)")
        #expect(report["usable"] == "zh en", "Chinese can't be typed: \(report)")
        #expect(report["state"] == "installed \(version)", "\(report)")
    }

    private static func expectOff(_ report: PackSwitchChild.Report, version: String? = "1.0.0") {
        #expect(report["starts"] == "", "Rime was started: \(report)")
        #expect(report["off"] == "true", "\(report)")
        #expect(report["usable"] == "en", "\(report)")
        #expect(report["installed"] == "true", "\(report)")
        if let version { #expect(report["version"] == version, "\(report)") }
        #expect(report["state"] == Self.isOff, "Settings has no row with the reason: \(report)")
    }

    private static func expectOffAfterAnError(_ report: PackSwitchChild.Report, version: String? = "1.0.0") {
        #expect(report["offBefore"] == "true", "the test missed its moment: \(report)")
        #expect(report.seconds("failedStarts") >= 1, "the engine was never asked to start: \(report)")
        Self.expectOff(report, version: version)
        Self.expectOffTitle(report)
        #expect(report["transfers"] == "false", "\(report)")
    }

    private static func expectOffTitle(_ report: PackSwitchChild.Report) {
        #expect(report["title"] == "The Chinese language pack is off for now", "\(report)")
        #expect(report["titleInChinese"] == "中文语言包已暂时停用", "\(report)")
    }

    @Test(arguments: [0, 1]) func withoutTwoCrashesInARowRimeStartsAsBefore(crashes: Int) throws {
        Self.expectOn(try Self.home(crashes: crashes).run("chinese-starts"), starts: "1.0.0")
    }

    @Test func afterTwoCrashesInARowRimeChecksEverythingOnce() throws {
        let home = try Self.home(crashes: 2)
        Self.expectOn(try home.run("chinese-starts"), starts: "1.0.0 checks everything")
        Self.expectOn(try home.run("chinese-starts"), starts: "1.0.0")
    }

    @Test func afterThreeCrashesInARowChineseIsOffAndTheRowSaysSo() throws {
        let home = try Self.home(crashes: 3)
        for _ in 0..<2 {
            let report = try home.run("chinese-starts")
            Self.expectOff(report)
            Self.expectOffTitle(report)
        }
    }

    @Test func aStartThatWorkedForgetsTheCrashesBeforeIt() throws {
        let home = try Self.home(crashes: 2)
        _ = try home.run("chinese-starts")
        for _ in 0..<2 { _ = try home.run("chinese-crashes-at-start", endsKilled: true) }
        Self.expectOn(try home.run("chinese-starts"), starts: "1.0.0 checks everything")
    }

    @Test func retryStartsRimeWithAFullCheckAndAsksTheLibraryNothing() throws {
        let home = try Self.home(crashes: 3)
        let retry = try home.run("chinese-retry")
        #expect(retry["offBefore"] == "true", "the test missed its moment: \(retry)")
        Self.expectOn(retry, starts: "1.0.0 checks everything")
        #expect(retry["done"] == "1", "\(retry)")
        #expect(retry["requests"] == "0", "\(retry)")
        #expect(retry["transfers"] == "false", "\(retry)")
        Self.expectOn(try home.run("chinese-starts"), starts: "1.0.0")
    }

    @Test func aRetryThatCrashesLeavesChineseOffAtTheNextLaunch() throws {
        let home = try Self.home(crashes: 3)
        _ = try home.run("chinese-retry-crashes", endsKilled: true)
        Self.expectOff(try home.run("chinese-starts"))
    }

    @Test func aRetryWhoseStartThrowsLeavesChineseOffWithTheRowNowAndAtTheNextLaunches() throws {
        let home = try Self.home(crashes: 3)
        Self.expectOffAfterAnError(try home.run("chinese-retry-fails"))
        for _ in 0..<2 {
            let next = try home.run("chinese-starts")
            Self.expectOff(next)
            Self.expectOffTitle(next)
        }
    }

    @Test func aSecondRetryTurnsChineseOnOnceTheEngineStarts() throws {
        let home = try Self.home(crashes: 3)
        let report = try home.run("chinese-retry-fails-then-works")
        #expect(report["offBefore"] == "true", "the test missed its moment: \(report)")
        #expect(report["failedStarts"] == "1", "the test missed its moment: \(report)")
        #expect(report["offAfterTheError"] == "true", "\(report)")
        #expect(report["stateAfterTheError"] == Self.isOff, "there is no row to retry from: \(report)")
        Self.expectOn(report, starts: "1.0.0 checks everything")
        #expect(report["requests"] == "0", "\(report)")
        #expect(report["transfers"] == "false", "\(report)")
        Self.expectOn(try home.run("chinese-starts"), starts: "1.0.0")
    }

    @Test func aStartThatThrowsIsNoThirdCrash() throws {
        let home = try Self.home(crashes: 2)
        let failed = try home.run("chinese-start-fails")
        #expect(failed["failedStarts"] == "1", "the test missed its moment: \(failed)")
        #expect(failed["off"] == "false", "\(failed)")
        Self.expectOn(try home.run("chinese-starts"), starts: "1.0.0 checks everything")
    }

    @Test func startingChineseAnotherWayTurnsItOnAgain() throws {
        let home = try Self.home(crashes: 3)
        let report = try home.run("chinese-started-another-way")
        #expect(report["offBefore"] == "true", "the test missed its moment: \(report)")
        Self.expectOn(report, starts: "1.0.0 checks everything")
        Self.expectOn(try home.run("chinese-starts"), starts: "1.0.0")
    }

    @Test func aNewerPackGoesInWithoutATrialOfTheOneThatIsOff() throws {
        let home = try Self.home(crashes: 3)
        let report = try home.run("chinese-updated-while-off")
        #expect(report["offBefore"] == "true", "the test missed its moment: \(report)")
        #expect(report.seconds("loadedAfter") >= 30, "\(report)")
        #expect(report.seconds("loadedAfter") < 60, "it waited for the old pack to type: \(report)")
        Self.expectOn(report, starts: "1.1.0 checks everything", version: "1.1.0")
        #expect(report["transfers"] == "false", "\(report)")
        Self.expectOn(try home.run("chinese-starts"), starts: "1.1.0", version: "1.1.0")
    }

    @Test func aNewerPackWhoseStartThrowsLeavesChineseOffWithTheRow() throws {
        let report = try Self.home(crashes: 3).run("chinese-updated-while-off-fails")
        Self.expectOffAfterAnError(report, version: nil)
    }

    @Test(arguments: ["chinese-removed-and-added", "chinese-removed-and-added-while-an-update-waits"])
    func removingChineseWhileItIsOffAndAddingItAgainWorks(scene: String) throws {
        let report = try Self.home(crashes: 3).run(scene)
        #expect(report["offBefore"] == "true", "the test missed its moment: \(report)")
        #expect(report["stateRemoved"] == "not installed", "\(report)")
        #expect(report["usableRemoved"] == "en", "\(report)")
        #expect(report["done"] == "1", "\(report)")
        Self.expectOn(report, starts: "1.0.0 checks everything")
    }

    @Test(arguments: ["chinese-removed-and-added-fails", "chinese-removed-and-added-while-an-update-waits-fails"])
    func addingChineseAgainWhileItIsOffKeepsTheRowWhenTheStartThrows(scene: String) throws {
        let report = try Self.home(crashes: 3).run(scene)
        #expect(report["stateRemoved"] == "not installed", "\(report)")
        #expect(report["usableRemoved"] == "en", "\(report)")
        Self.expectOffAfterAnError(report)
    }

    @Test func quittingOnPurposeIsNoCrash() throws {
        let home = try Self.home(crashes: 0)
        for _ in 0..<4 { Self.expectOn(try home.run("chinese-quits-at-start"), starts: "1.0.0") }
        Self.expectOn(try home.run("chinese-starts"), starts: "1.0.0")
    }

    @Test func anUpdatedAppOrPackOrANewDayIsTriedAnew() throws {
        Self.expectOn(try Self.home(crashes: 3).run("chinese-starts-in-an-updated-app"), starts: "1.0.0")
        Self.expectOn(try Self.home(crashes: 3).run("chinese-starts-with-another-pack"), starts: "1.0.1 checks everything", version: "1.0.1")
        Self.expectOn(try Self.home(crashes: 3).run("chinese-starts-a-day-later"), starts: "1.0.0 checks everything")
    }

    static let scenes = (name: "ChineseCrashes", swift: #"""
    import AllInOneIMECore
    import Foundation

    enum ChineseStartRecord {
        static let file = Places.home.appendingPathComponent("chinese-starts.json")
        static let starts = EngineStartGuard(
            load: { try? Data(contentsOf: file) },
            save: { record in
                if let record {
                    try? record.write(to: file, options: .atomic)
                } else {
                    try? FileManager.default.removeItem(at: file)
                }
            },
            now: { Date(timeIntervalSinceReferenceDate: ChildClock.shared.date) })
    }

    @MainActor
    enum ChineseCrashes {
        static let all: [String: Scene] = [
            "chinese-starts": starts, "chinese-crashes-at-start": crashesAtStart, "chinese-quits-at-start": quitsAtStart,
            "chinese-retry": retry, "chinese-retry-crashes": retryCrashes, "chinese-started-another-way": startedAnotherWay,
            "chinese-updated-while-off": updatedWhileOff, "chinese-removed-and-added": removedAndAdded,
            "chinese-removed-and-added-while-an-update-waits": removedAndAddedWhileAnUpdateWaits,
            "chinese-starts-in-an-updated-app": startsInAnUpdatedApp, "chinese-starts-with-another-pack": startsWithAnotherPack,
            "chinese-starts-a-day-later": startsADayLater, "chinese-start-fails": startFails,
            "chinese-retry-fails": retryFails, "chinese-retry-fails-then-works": retryFailsThenWorks,
            "chinese-updated-while-off-fails": updatedWhileOffFails, "chinese-removed-and-added-fails": removedAndAddedFails,
            "chinese-removed-and-added-while-an-update-waits-fails": removedAndAddedWhileAnUpdateWaitsFails,
        ]
        private static var appVersion = "0.8.0"

        static func starts() async throws {
            if Stage.version == "none" { try PackShelf.install("1.0.0") }
            launch()
            tell()
            ChineseStartRecord.starts.worked()
        }

        static func crashesAtStart() async throws {
            Stage.rime.onLoad = { _ in crash() }
            launch()
        }

        static func quitsAtStart() async throws {
            launch()
            tell()
            ChineseStartRecord.starts.endedOnPurpose()
        }

        static func retry() async throws {
            launch()
            report("offBefore", RimeStartup.isOff)
            var done = 0
            Stage.packs.download(Stage.pack) { done += 1 }
            try await Stage.calm()
            report("done", done)
            tell()
            ChineseStartRecord.starts.worked()
        }

        static func retryCrashes() async throws {
            launch()
            Stage.rime.onLoad = { _ in crash() }
            Stage.packs.download(Stage.pack)
            try await Stage.calm()
        }

        static func startFails() async throws {
            Stage.rime.failsToStart = true
            launch()
            tell()
            ChineseStartRecord.starts.endedOnPurpose()
        }

        static func retryFails() async throws {
            try await launchAndRetryInVain()
            tell()
            ChineseStartRecord.starts.endedOnPurpose()
        }

        static func retryFailsThenWorks() async throws {
            try await launchAndRetryInVain()
            report("offAfterTheError", RimeStartup.isOff)
            report("stateAfterTheError", Stage.state)
            Stage.rime.failsToStart = false
            Stage.packs.download(Stage.pack)
            try await Stage.calm()
            tell()
            ChineseStartRecord.starts.worked()
        }

        private static func launchAndRetryInVain() async throws {
            launch()
            report("offBefore", RimeStartup.isOff)
            Stage.rime.failsToStart = true
            Stage.packs.download(Stage.pack)
            try await Stage.calm()
        }

        static func startedAnotherWay() async throws {
            launch()
            report("offBefore", RimeStartup.isOff)
            RimeStartup.start()
            tell()
            ChineseStartRecord.starts.worked()
        }

        static func updatedWhileOff() async throws {
            try PackShelf.offer(Stage.new)
            let start = Stage.now
            launch()
            report("offBefore", RimeStartup.isOff)
            User.isAway()
            try await Stage.pass(30)
            try await Stage.until("Rime loads the new pack, with the clock standing still") { Stage.rime.loaded == Stage.new }
            report("loadedAfter", Stage.now - start)
            try await Stage.theEnd()
            tell()
            ChineseStartRecord.starts.worked()
        }

        static func updatedWhileOffFails() async throws {
            try PackShelf.offer(Stage.new)
            launch()
            report("offBefore", RimeStartup.isOff)
            Stage.rime.failsToStart = true
            User.isAway()
            try await Stage.pass(30)
            try await Stage.until("the engine throws with the new pack") { Stage.rime.failedStarts > 0 }
            try await Stage.theEnd()
            tell()
        }

        static func removedAndAdded() async throws {
            try PackShelf.offer("1.0.0")
            launch()
            report("offBefore", RimeStartup.isOff)
            try await removeAndAdd()
        }

        static func removedAndAddedFails() async throws {
            try PackShelf.offer("1.0.0")
            launch()
            report("offBefore", RimeStartup.isOff)
            try await removeAndAddInVain()
        }

        static func removedAndAddedWhileAnUpdateWaits() async throws {
            try await launchWithAnUpdateWaiting()
            try await removeAndAdd()
        }

        static func removedAndAddedWhileAnUpdateWaitsFails() async throws {
            try await launchWithAnUpdateWaiting()
            try await removeAndAddInVain()
        }

        private static func launchWithAnUpdateWaiting() async throws {
            try PackShelf.offer(Stage.new)
            launch()
            report("offBefore", RimeStartup.isOff)
            User.types()
            try await Stage.pass(30)
            try await Stage.until("the update waits for quiet") { Stage.updates.asks > 0 }
            try await Stage.calm()
        }

        static func startsInAnUpdatedApp() async throws {
            appVersion = "0.8.1"
            launch()
            tell()
        }

        static func startsWithAnotherPack() async throws {
            try LanguagePackStore().remove(Stage.pack)
            try PackShelf.install("1.0.1")
            launch()
            tell()
        }

        static func startsADayLater() async throws {
            ChildClock.shared.closeTheLid(for: 86_400)
            launch()
            tell()
        }

        private static func removeAndAdd() async throws {
            Stage.packs.remove(Stage.pack)
            report("stateRemoved", Stage.state)
            report("usableRemoved", usable)
            var done = 0
            Stage.packs.download(Stage.pack) { done += 1 }
            try await Stage.until("Chinese is added again") { done > 0 }
            try await Stage.calm()
            report("done", done)
            tell()
        }

        private static func removeAndAddInVain() async throws {
            Stage.rime.failsToStart = true
            Stage.packs.remove(Stage.pack)
            report("stateRemoved", Stage.state)
            report("usableRemoved", usable)
            Stage.packs.download(Stage.pack)
            try await Stage.until("adding Chinese again is over") { !Stage.packs.isTransferring }
            try await Stage.calm()
            tell()
        }

        private static func launch() {
            RimeStartup.crashGuard = RimeStartup.CrashGuard(
                begin: { pack, askedByUser in
                    let start = ChineseStartRecord.starts.begin(identity: "\(appVersion)|\(pack)", askedByUser: askedByUser)
                    if start == .skipped { Stage.packs.turnedOff(.chinesePinyin, why: "Chinese crashed at start") }
                    return start
                },
                failed: { ChineseStartRecord.starts.endedOnPurpose() })
            Stage.packs.launch()
        }

        private static var usable: String {
            Stage.packs.usable([.chinese, .english]).map(\.rawValue).joined(separator: " ")
        }

        private static func title(in language: String) -> String {
            UIText.choice = language
            return LanguagePackManager.failedTitle(Stage.pack, installed: Stage.packs.isInstalled(Stage.pack))
        }

        private static func tell() {
            let starts = Stage.rime.loads.map { $0.checksEverything ? "\($0.version) checks everything" : $0.version }
            report("starts", starts.joined(separator: ", "))
            report("failedStarts", Stage.rime.failedStarts)
            report("off", RimeStartup.isOff)
            report("usable", usable)
            report("installed", Stage.packs.isInstalled(Stage.pack))
            report("version", Stage.version)
            report("state", Stage.state)
            report("titleInChinese", title(in: "zh"))
            report("title", title(in: "en"))
            report("requests", ShelfProtocol.requests)
            report("transfers", Stage.packs.isTransferring)
        }

        private nonisolated static func crash() {
            Trace.add("the app crashes")
            kill(getpid(), SIGKILL)
            while true { pause() }
        }
    }
    """#)
}
