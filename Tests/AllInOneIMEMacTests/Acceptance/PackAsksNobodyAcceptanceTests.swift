import Foundation
import Testing

struct PackAsksNobodyAcceptanceTests {
    @Test(arguments: ["no-chinese-pack", "updates-switched-off", "no-checks-in-the-background", "not-the-installed-app", "another-folder"])
    func noRequestGoesOut(scene: String) throws {
        let report = try PackSwitchChild.run(scene)
        #expect(report["requests"] == "0", "\(report)")
        #expect(report["changed"] == "false", "\(report)")
        #expect(report["transfers"] == "false", "an update that does nothing keeps the app from its own: \(report)")
    }

    @Test func theSwitchTurnedOffWhileAPackWaitsStopsIt() throws {
        let report = try PackSwitchChild.run("switched-off-while-it-waits")
        #expect(report["requestsBefore"] == "2", "the index and its signature: \(report)")
        #expect(report["requestsAfter"] == "0", "\(report)")
        #expect(report["changed"] == "false", "\(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test func withThePackAndTheSwitchOnRequestsGoOut() throws {
        let report = try PackSwitchChild.run("switched-on")
        #expect(report["requests"] != "0", "the scenes of this suite would not notice a request: \(report)")
        #expect(report["changed"] == "true", "\(report)")
    }

    static let scenes = (name: "Asks", swift: #"""
    import AllInOneIMECore
    import Foundation

    @MainActor
    enum Asks {
        static let all: [String: Scene] = [
            "no-chinese-pack": noChinesePack, "updates-switched-off": switchedOff, "no-checks-in-the-background": noChecks,
            "not-the-installed-app": notInstalled, "another-folder": anotherFolder, "switched-on": switchedOn,
            "switched-off-while-it-waits": switchedOffWhileItWaits,
        ]

        static func noChinesePack() async throws {
            try PackShelf.offer(Stage.new)
            LiveConfig.currentIfValid?.setOrder([Language.english])
            Stage.packs.launch()
            try await aDayPasses()
        }

        static func switchedOff() async throws {
            LiveConfig.currentIfValid?.checkForUpdates = false
            try Stage.start()
            try await aDayPasses()
        }

        static func noChecks() async throws {
            Stage.updates.checksInBackground = false
            try Stage.start()
            try await aDayPasses()
        }

        static func notInstalled() async throws {
            UpdateLocations.runningIsInstalled = false
            try Stage.start()
            try await aDayPasses()
        }

        static func anotherFolder() async throws {
            try PackShelf.install("1.0.0")
            try PackShelf.offer(Stage.new)
            RimeDirectories.override = PackShelf.unpacked("1.0.0")
            Stage.packs.launch()
            try await aDayPasses()
        }

        static func switchedOn() async throws {
            try Stage.start()
            try await aDayPasses()
        }

        static func switchedOffWhileItWaits() async throws {
            try Stage.start()
            User.types()
            let watch = Watch()
            try await Stage.pass(30)
            try await Stage.until("the update asks whether anybody types") { Stage.updates.asks > 0 }
            try await Stage.calm()
            let before = ShelfProtocol.requests
            report("requestsBefore", before)
            LiveConfig.currentIfValid?.checkForUpdates = false
            try await Stage.pass(1200) { watch.look() }
            try await Stage.theEnd()
            watch.look()
            report("requestsAfter", ShelfProtocol.requests - before)
            report("changed", watch.changedAt != nil)
            report("transfers", Stage.packs.isTransferring)
        }

        private static func aDayPasses() async throws {
            User.isAway()
            let watch = Watch()
            for _ in 0..<3 {
                try await Stage.pass(40)
                try await Stage.theEnd()
                Stage.packs.updateSilently()
                try await Stage.theEnd()
            }
            watch.look()
            report("requests", ShelfProtocol.requests)
            report("changed", watch.changedAt != nil)
            report("transfers", Stage.packs.isTransferring)
        }
    }
    """#)
}
