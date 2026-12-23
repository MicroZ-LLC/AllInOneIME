import Foundation
import Testing

struct PackTurnsAcceptanceTests {
    @Test(arguments: ["click-while-it-waits", "click-while-it-downloads", "click-on-trial"])
    func aClickDuringASilentUpdateEndsWithTheNewPack(scene: String) throws {
        let report = try PackSwitchChild.run(scene)
        #expect(report["version"] == "1.1.0", "\(report)")
        #expect(report["state"] == "installed 1.1.0", "\(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "the pack did not go in exactly once: \(report)")
        #expect(report["others"] == "", "something is left of the two updates: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
        #expect(report["done"] == "1", "the click was not answered once: \(report)")
        #expect(report.seconds("mainThreadWaited") < 0.5, "the click holds the main thread: \(report)")
    }

    @Test(arguments: ["remove-while-it-waits", "remove-while-it-downloads", "remove-on-trial", "remove-on-the-trial-of-a-click"])
    func aPackRemovedDuringAnUpdateIsGone(scene: String) throws {
        let report = try PackSwitchChild.run(scene)
        #expect(report["version"] == "none", "the pack is still there, or came back: \(report)")
        #expect(report["state"] == "not installed", "\(report)")
        #expect(report["others"] == "", "something is left of the update: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
        #expect(report["stateRightAfterTheCall"] == "not installed", "Settings still shows the pack that was removed: \(report)")
        #expect(report["onTheList"] == "false", "\(report)")
        #expect(report["requestsAfterwards"] == "0", "the removed pack still asks the library: \(report)")
        #expect(report.seconds("mainThreadWaited") < 0.5, "the removal holds the main thread: \(report)")
    }

    @Test(arguments: ["remove-on-trial", "remove-on-the-trial-of-a-click"])
    func aTrialIsFinishedBeforeThePackIsRemoved(scene: String) throws {
        let report = try PackSwitchChild.run(scene)
        #expect(report["versionRightAfterTheCall"] == "1.1.0", "the pack was taken away from under the trial: \(report)")
    }

    @Test func theLastOfTwoClicksCountsWhenItRemoves() throws {
        let report = try PackSwitchChild.run("click-then-remove-on-trial")
        #expect(report["version"] == "none", "the pack was removed last and is still there: \(report)")
        #expect(report["state"] == "not installed", "\(report)")
        #expect(report["stateRightAfterTheCall"] == "not installed", "\(report)")
        #expect(report["onTheList"] == "false", "the language came back to the list without its pack: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test func aClickAfterARemovalOnTrialKeepsThePack() throws {
        expectThePackIsThere(try PackSwitchChild.run("remove-then-click-on-trial"))
    }

    @Test(arguments: ["click-remove-click-on-trial", "remove-then-click-on-the-trial-of-a-click"])
    func aClickIsNotSwallowedWhileTheClickBeforeTheRemovalStillEnds(scene: String) throws {
        expectThePackIsThere(try PackSwitchChild.run(scene))
    }

    private func expectThePackIsThere(_ report: PackSwitchChild.Report) {
        #expect(report["version"] == "1.1.0", "the pack was asked for last and is gone: \(report)")
        #expect(report["state"] == "installed 1.1.0", "\(report)")
        #expect(report["done"] == "1", "the last click was not answered once: \(report)")
        #expect(report["onTheList"] == "true", "the language is not on the list: \(report)")
        #expect(report["others"] == "", "something is left of the updates: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test func aRemovalTakenBackWhileAnUpdateWaitsLeavesThePackAsItIs() throws {
        let report = try PackSwitchChild.run("remove-then-click-while-it-waits")
        #expect(report["version"] == "1.0.0", "\(report)")
        #expect(report["state"] == "installed 1.0.0", "\(report)")
        #expect(report["done"] == "1", "\(report)")
        #expect(report["onTheList"] == "true", "\(report)")
        #expect(report["downloads"] == "1", "the pack that never went away was downloaded again: \(report)")
        #expect(report["others"] == "", "\(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test func aClickCancelledBeforeTheSwitchLeavesNothing() throws {
        let report = try PackSwitchChild.run("cancel-while-it-downloads")
        #expect(report["version"] == "1.0.0", "\(report)")
        #expect(report["state"] == "installed 1.0.0", "\(report)")
        #expect(report["loads"] == "1.0.0", "Rime was stopped for a pack that never came: \(report)")
        #expect(report["others"] == "", "something is left of the download: \(report)")
        #expect(report["done"] == "0", "\(report)")
    }

    @Test func aClickCancelledOnItsTrialLetsTheSwitchEnd() throws {
        let report = try PackSwitchChild.run("cancel-on-the-trial-of-a-click")
        #expect(report["version"] == "1.1.0", "the switch was broken off half way: \(report)")
        #expect(report["state"] == "installed 1.1.0", "Settings and the folder do not agree: \(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "\(report)")
        #expect(report["others"] == "", "\(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    static let scenes = (name: "Turns", swift: #"""
    import AllInOneIMECore
    import Foundation

    @MainActor
    enum Turns {
        static let all: [String: Scene] = [
            "click-while-it-waits": { try await waits { click() } },
            "click-while-it-downloads": { try await downloads { click() } },
            "click-on-trial": { try await onTrial { click() } },
            "click-then-remove-on-trial": { try await onTrial { click(); remove() } },
            "remove-then-click-on-trial": { try await onTrial { remove(); click() } },
            "remove-then-click-while-it-waits": { try await waits { remove(); click() } },
            "click-remove-click-on-trial": { try await onTrial { click(); remove(); click() } },
            "remove-while-it-waits": { try await waits { remove() } },
            "remove-while-it-downloads": { try await downloads { remove() } },
            "remove-on-trial": { try await onTrial { remove() } },
            "remove-on-the-trial-of-a-click": { try await onTheTrialOfAClick { remove() } },
            "remove-then-click-on-the-trial-of-a-click": { try await onTheTrialOfAClick { remove(); click() } },
            "cancel-on-the-trial-of-a-click": { try await onTheTrialOfAClick { cancel() } },
            "cancel-while-it-downloads": cancelWhileItDownloads,
        ]
        private static var done = 0
        private static var onTheList = true
        private static var waited = Duration.zero

        private static func click() {
            timed {
                Stage.packs.download(Stage.pack) {
                    done += 1
                    onTheList = true
                }
            }
        }

        private static func remove() {
            onTheList = false
            timed { Stage.packs.remove(Stage.pack) }
        }

        private static func cancel() { timed { Stage.packs.cancel(Stage.pack) } }
        private static func timed(_ call: () -> Void) { waited = max(waited, ContinuousClock().measure(call)) }

        private static func ask(_ act: () -> Void) {
            act()
            report("stateRightAfterTheCall", Stage.state)
            report("versionRightAfterTheCall", Stage.version)
        }

        private static func waits(_ act: () -> Void) async throws {
            try Stage.start()
            try await Stage.downloadsUntilTheUserIsBack()
            User.types()
            ask(act)
            try await tellTheEnd()
        }

        private static func downloads(_ act: () -> Void) async throws {
            try Stage.start()
            User.isAway()
            ShelfProtocol.hold(Stage.archive)
            try await Stage.pass(30)
            try await Stage.until("the download begins") { ShelfProtocol.waits(for: Stage.archive) }
            ask(act)
            try await Stage.until("the silent download is over") { !ShelfProtocol.waits(for: Stage.archive) || ShelfProtocol.asked(Stage.archive) > 1 }
            ShelfProtocol.release(Stage.archive)
            try await tellTheEnd()
        }

        private static func onTrial(_ act: () -> Void) async throws {
            Stage.rime.readyAfter[Stage.new] = 60
            try Stage.start()
            User.isAway()
            try await Stage.pass(30)
            try await theTrialRuns()
            ask(act)
            try await tellTheEnd()
        }

        private static func onTheTrialOfAClick(_ act: () -> Void) async throws {
            Stage.rime.readyAfter[Stage.new] = 60
            try Stage.start()
            try await Stage.pass(10)
            click()
            try await theTrialRuns()
            ask(act)
            try await tellTheEnd()
        }

        private static func cancelWhileItDownloads() async throws {
            try Stage.start()
            try await Stage.pass(10)
            ShelfProtocol.hold(Stage.archive)
            User.types()
            click()
            try await Stage.until("the download begins") { ShelfProtocol.waits(for: Stage.archive) }
            cancel()
            try await Stage.until("the download is given up") { !ShelfProtocol.waits(for: Stage.archive) }
            User.types()
            try await tellTheEnd()
        }

        private static func theTrialRuns() async throws {
            try await Stage.until("the new pack is on trial") { Stage.rime.loaded == Stage.new }
            try await Stage.calm()
        }

        private static func tellTheEnd() async throws {
            try await Stage.theEnd()
            let requests = ShelfProtocol.requests
            User.isAway()
            try await Stage.pass(1200, by: 60)
            report("requestsAfterwards", ShelfProtocol.requests - requests)
            report("version", Stage.version)
            report("state", Stage.state)
            report("loads", Stage.rime.loads.map(\.version).joined(separator: " "))
            report("others", Stage.others)
            report("transfers", Stage.packs.isTransferring)
            report("done", done)
            report("downloads", ShelfProtocol.asked(Stage.archive))
            report("onTheList", onTheList)
            report("mainThreadWaited", Double(waited.components.seconds) + Double(waited.components.attoseconds) / 1e18)
        }
    }
    """#)
}
