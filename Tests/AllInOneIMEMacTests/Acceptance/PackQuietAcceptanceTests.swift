import Foundation
import Testing

struct PackQuietAcceptanceTests {
    private static let backBeforeTheSwitch = Result { try PackSwitchChild.run("back-before-the-switch") }

    @Test func theUserWhoComesBackBeforeTheSwitchKeepsTheOldPackUntilItIsQuietAgain() throws {
        let report = try Self.backBeforeTheSwitch.get()
        #expect(report["versionWhileTyping"] == "1.0.0", "\(report)")
        #expect(report["versionBeforeTenQuietMinutes"] == "1.0.0", "\(report)")
        #expect(report.seconds("changedAfterTheLastKey") >= 600, "the folder or Rime changed too early: \(report)")
        #expect(report["keysThatCameOutAsLetters"] == "0", "\(report)")
        #expect(report["stateAtTheEnd"] == "installed 1.1.0", "\(report)")
        #expect(report["downloads"] == "1", "what was downloaded before the user came back was not used: \(report)")
    }

    @Test func aDownloadAndATrialAreTransfersAndWaitingIsNone() throws {
        let report = try Self.backBeforeTheSwitch.get()
        #expect(report["transfersWhileItDownloads"] == "true", "\(report)")
        #expect(report["transfersWhileItWaits"] == "false", "a waiting pack counts as a transfer, so nothing is ever quiet: \(report)")
        #expect(report["transfersOnTrial"] == "true", "the app could quit in the trial: \(report)")
        #expect(report["toldOnTrial"] == "", "Settings is told of the new version before it has typed: \(report)")
        #expect(report["transfersAtTheEnd"] == "false", "\(report)")
    }

    @Test func thePackGoesFirstAndTheAppUpdateFollows() throws {
        let report = try PackSwitchChild.run("app-waits-too-pack-first")
        #expect(report["packWhenTheAppInstalls"] == "installed 1.1.0", "the app went in during the pack's update: \(report)")
        #expect(report["transfersWhenTheAppInstalls"] == "false", "\(report)")
        #expect(report["rimeWhenTheAppInstalls"] == "1.0.0 1.1.0", "\(report)")
        #expect(report.seconds("packAfterTheLastKey") >= 600, "\(report)")
        #expect(report.seconds("appAfterTheLastKey") > report.seconds("packAfterTheLastKey"), "\(report)")
    }

    @Test func theAppUpdateGoesFirstAndThePackFollowsInTheNewApp() throws {
        let home = try PackSwitchChild.Home()
        let first = try home.run("app-waits-too-app-first")
        #expect(first.seconds("appAfterTheLastKey") >= 600, "\(first)")
        #expect(first["packWhileTheAppInstalls"] == "installed 1.0.0", "the pack changed while the app installed its update: \(first)")
        #expect(first["changedWhileTheAppInstalls"] == "false", "\(first)")
        let second = try home.run("the-app-starts-again")
        #expect(second["stateAtTheEnd"] == "installed 1.1.0", "the pack waits for ever after the app's update: \(second)")
    }

    @Test func anAppUpdateThatFailsLeavesTheWayFreeForThePack() throws {
        let report = try PackSwitchChild.run("app-update-fails")
        #expect(report["packWhileTheAppInstalls"] == "installed 1.0.0", "\(report)")
        #expect(report["stateAtTheEnd"] == "installed 1.1.0", "the pack waits for ever after the app's failed update: \(report)")
    }

    static let scenes = (name: "Quiet", swift: #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import Foundation

    @MainActor
    enum Quiet {
        static let all: [String: Scene] = [
            "back-before-the-switch": backBeforeTheSwitch, "app-waits-too-pack-first": packFirst, "app-waits-too-app-first": appFirst,
            "the-app-starts-again": theAppStartsAgain, "app-update-fails": appUpdateFails,
        ]

        static func backBeforeTheSwitch() async throws {
            Stage.rime.readyAfter[Stage.new] = 30
            try Stage.start()
            let watch = Watch()
            try await Stage.downloadsUntilTheUserIsBack { watch.look() }
            var transfers = Stage.packs.isTransferring
            for _ in 0..<30 {
                User.types()
                try await Stage.pass(10) { watch.look() }
                transfers = transfers || Stage.packs.isTransferring
            }
            let lastKey = Stage.updates.lastKey
            report("versionWhileTyping", Stage.version)
            try await Stage.pass(lastKey + 590 - Stage.now) {
                watch.look()
                transfers = transfers || Stage.packs.isTransferring
            }
            report("transfersWhileItWaits", transfers)
            report("versionBeforeTenQuietMinutes", Stage.version)
            try await Stage.pass(until: "the new pack is on trial") {
                watch.look()
                return Stage.rime.loaded == Stage.new
            }
            report("transfersOnTrial", Stage.packs.isTransferring)
            report("toldOnTrial", Stage.statesShown)
            try await Stage.theEnd()
            report("changedAfterTheLastKey", watch.changed(after: lastKey))
            report("keysThatCameOutAsLetters", User.letters)
            report("transfersAtTheEnd", Stage.packs.isTransferring)
            report("stateAtTheEnd", Stage.state)
            report("downloads", ShelfProtocol.asked(Stage.archive))
        }

        static func packFirst() async throws {
            Stage.rime.readyAfter[Stage.new] = 30
            try Stage.start()
            User.types()
            let app = AppUpdate()
            let watch = Watch()
            try await untilThePackWaits()
            User.types()
            let lastKey = Stage.now
            try await app.goesOn { watch.look() }
            report("packAfterTheLastKey", watch.changed(after: lastKey))
            report("appAfterTheLastKey", app.installedAt - lastKey)
            report("packWhenTheAppInstalls", app.pack)
            report("transfersWhenTheAppInstalls", app.transfers)
            report("rimeWhenTheAppInstalls", app.loads)
        }

        static func appFirst() async throws {
            let watch = try await theAppInstalls()
            report("changedWhileTheAppInstalls", watch.changedAt != nil)
        }

        static func theAppStartsAgain() async throws {
            Stage.packs.launch()
            User.isAway()
            try await Stage.pass(30)
            try await Stage.pass(until: "the new pack is in") { Stage.state == "installed 1.1.0" }
            try await Stage.theEnd()
            report("stateAtTheEnd", Stage.state)
        }

        static func appUpdateFails() async throws {
            _ = try await theAppInstalls()
            Stage.updates.state = .idle
            try await Stage.pass(until: "the new pack is in") { Stage.state == "installed 1.1.0" }
            try await Stage.theEnd()
            report("stateAtTheEnd", Stage.state)
        }

        private static func theAppInstalls() async throws -> Watch {
            try Stage.start()
            User.types()
            let app = AppUpdate()
            let watch = Watch()
            try await untilThePackWaits()
            try await Stage.pass(10)
            User.types()
            let lastKey = Stage.now
            try await app.goesOn { watch.look() }
            report("appAfterTheLastKey", app.installedAt - lastKey)
            try await Stage.pass(1200) { watch.look() }
            report("packWhileTheAppInstalls", Stage.state)
            return watch
        }

        private static func untilThePackWaits() async throws {
            try await Stage.pass(30)
            try await Stage.until("the update asks whether anybody types") { Stage.updates.asks > 0 }
            try await Stage.calm()
        }
    }

    @MainActor
    final class AppUpdate {
        private static let manifest = Data(#"{"schema":1,"version":"0.8.0","build":"40","minimumSystemVersion":"14.0","url":"https://app.test/a.zip","sha256":"0","size":1}"#.utf8)
        private(set) var installedAt: TimeInterval = .infinity
        private(set) var pack = "never"
        private(set) var transfers = false
        private(set) var loads = "never"
        private let updater: AutomaticUpdater<String>

        init() {
            let manifest = try? JSONDecoder().decode(UpdateManifest.self, from: Self.manifest)
            let told = KeptInMemory(suiteName: "com.allinoneime.tests.kept-in-memory")!
            told.set(Foundation.Date(timeIntervalSinceReferenceDate: 0), forKey: AutomaticUpdateKeys.told)
            updater = AutomaticUpdater<String>(defaults: told) { $0.version }
            updater.config = { LiveConfig.currentIfValid }
            updater.uptime = { ChildClock.shared.now }
            updater.inPlace = { true }
            updater.offer = { manifest }
            updater.quiet = { Stage.updates.quiet() }
            updater.install = { [weak self] _, manifest in self?.installs(manifest) }
        }

        func goesOn(_ look: () -> Void) async throws {
            let end = ContinuousClock.now + .seconds(60)
            while installedAt == .infinity {
                guard ContinuousClock.now < end else { throw Missed("the app's update waits for ever") }
                try await Stage.pass(10) { look() }
                await updater.step()
            }
        }

        private func installs(_ manifest: UpdateManifest) {
            Trace.add("the app installs its update")
            (installedAt, pack, transfers) = (Stage.now, Stage.state, Stage.packs.isTransferring)
            loads = Stage.rime.loads.map(\.version).joined(separator: " ")
            Stage.updates.state = .installing(manifest)
        }
    }

    final class KeptInMemory: Foundation.UserDefaults, @unchecked Sendable {
        private var values: [String: Any] = [:]
        override func object(forKey key: String) -> Any? { values[key] }
        override func string(forKey key: String) -> String? { values[key] as? String }
        override func data(forKey key: String) -> Data? { values[key] as? Data }
        override func set(_ value: Any?, forKey key: String) { values[key] = value }
        override func removeObject(forKey key: String) { values[key] = nil }
    }
    """#)
}
