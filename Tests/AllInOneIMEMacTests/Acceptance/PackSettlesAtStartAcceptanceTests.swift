import Foundation
import Testing

struct PackSettlesAtStartAcceptanceTests {
    @Test(arguments: ["cut-while-rime-loads", "cut-while-it-types"])
    func aSwitchThatWasCutOffIsSettledBeforeRimeStarts(scene: String) throws {
        let home = try PackSwitchChild.Home()
        _ = try home.run(scene, endsKilled: true)
        let start = try home.run("start")
        #expect(start["versionOnDisk"] == "1.1.0", "the test missed its moment, the new pack was not on trial: \(start)")
        #expect(start["starts"] == "1.0.0 checks everything", "Rime starts with the pack on trial, or trusts what it built of it: \(start)")
        #expect(start["state"] == "installed 1.0.0", "\(start)")
        #expect(start["spare"] == "false", "the pack that was on trial is still there: \(start)")

        let next = try home.run("start")
        #expect(next["starts"] == "1.0.0", "Rime checks everything at every start: \(next)")

        let later = try home.run("start-and-look")
        #expect(later["looksAtTheIndex"] == "true", "the test never came to the look: \(later)")
        #expect(later["downloads"] == "0", "the version that was cut off is tried again by itself: \(later)")
        #expect(later["state"] == "installed 1.0.0", "\(later)")
    }

    @Test func leftoversOfYesterdayAreClearedAndTodaysStay() throws {
        let report = try PackSwitchChild.run("start-with-leftovers")
        #expect(report["others"] == ".zh-pinyin.tmp-today", "\(report)")
        #expect(report["state"] == "installed 1.0.0", "\(report)")
        #expect(report["starts"] == "1.0.0 checks everything", "\(report)")
    }

    @Test(arguments: ["start-not-installed", "start-with-another-folder"])
    func aBuildThatIsNotTheInstalledAppSettlesAndClearsNothing(scene: String) throws {
        let home = try PackSwitchChild.Home()
        _ = try home.run("cut-while-it-types", endsKilled: true)
        let other = try home.run(scene)
        #expect(other["versionOnDisk"] == "1.1.0", "the test missed its moment: \(other)")
        #expect(other["spare"] == "true", "\(other)")
        #expect(other["changed"] == "", "\(other)")
        if scene == "start-not-installed" {
            #expect(other["starts"] == "1.1.0", "Rime checks everything although nothing was settled: \(other)")
        }

        let installed = try home.run("start")
        #expect(installed["starts"] == "1.0.0 checks everything", "nothing was left for the installed app to settle: \(installed)")
    }

    static let scenes = (name: "Starts", swift: #"""
    import AllInOneIMECore
    import Foundation

    @MainActor
    enum Starts {
        static let all: [String: Scene] = [
            "cut-while-rime-loads": cutWhileRimeLoads, "cut-while-it-types": cutWhileItTypes, "start": start, "start-and-look": startAndLook,
            "start-with-leftovers": startWithLeftovers, "start-not-installed": startNotInstalled, "start-with-another-folder": startWithAnotherFolder,
        ]

        static func cutWhileRimeLoads() async throws {
            Stage.rime.onLoad = { if $0 == "1.1.0" { cut() } }
            try await switches()
        }

        static func cutWhileItTypes() async throws {
            Stage.rime.onTrial = { if $0 == "1.1.0" { cut() } }
            try await switches()
        }

        static func start() async throws {
            report("versionOnDisk", versionOnDisk())
            Stage.packs.launch()
            tell()
        }

        static func startAndLook() async throws {
            try Stage.sixHoursPass()
            Stage.packs.launch()
            User.isAway()
            try await Stage.pass(30)
            try await Stage.theEnd()
            report("looksAtTheIndex", ShelfProtocol.asked(PackShelf.index) > 0)
            report("downloads", ShelfProtocol.asked(Stage.archive))
            tell()
        }

        static func startWithLeftovers() async throws {
            try PackShelf.install("1.0.0")
            try leave(["tmp-old", "removing-old"], days: 2)
            try leave(["tmp-today"], days: 0)
            Stage.packs.launch()
            tell()
            try await Stage.until("the old leftovers are gone") { !Stage.others.contains("old") }
            report("others", Stage.others)
        }

        static func startNotInstalled() async throws {
            UpdateLocations.runningIsInstalled = false
            try await touchesNothing()
        }

        static func startWithAnotherFolder() async throws {
            RimeDirectories.override = PackShelf.unpacked("1.0.0")
            try await touchesNothing()
        }

        private static func touchesNothing() async throws {
            try leave(["tmp-old", "removing-old"], days: 2)
            report("versionOnDisk", versionOnDisk())
            let before = Stage.files(in: Places.packs)
            Stage.packs.launch()
            tell()
            try await Stage.rest()
            let after = Stage.files(in: Places.packs)
            report("changed", (before.filter { !after.contains($0) } + after.filter { !before.contains($0) }).joined(separator: ", "))
        }

        private static func switches() async throws {
            try Stage.start()
            User.isAway()
            try await Stage.pass(30)
            try await Stage.theEnd()
        }

        private static func tell() {
            let starts = Stage.rime.loads.map { $0.checksEverything ? "\($0.version) checks everything" : $0.version }
            report("starts", starts.joined(separator: ", "))
            report("state", Stage.state)
            report("spare", Stage.keeps("spare"))
        }

        private static func versionOnDisk() -> String {
            let file = Places.packs.appendingPathComponent("zh-pinyin/install.json")
            let record = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(LanguagePackRecord.self, from: $0) }
            return record?.version ?? "none"
        }

        private static func leave(_ names: [String], days: Double) throws {
            for name in names {
                let folder = Places.packs.appendingPathComponent(".zh-pinyin.\(name)", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Data("left".utf8).write(to: folder.appendingPathComponent("pack.tar.xz"))
                let date = Date(timeIntervalSinceNow: -days * 86_400)
                try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: folder.path)
            }
        }

        private nonisolated static func cut() {
            Trace.add("the app is cut off")
            kill(getpid(), SIGKILL)
            while true { pause() }
        }
    }
    """#)
}
