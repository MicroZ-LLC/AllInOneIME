import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

@MainActor
struct AutomaticUpdaterDiscardTests {
    @Test func aStagedUpdateNoLongerWantedIsDiscardedOnce() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.ready(updater)
        world.hasQuiet = false
        await updater.step()
        #expect(world.stageCalls == ["0.8.0"] && world.installs.isEmpty && world.discards.isEmpty)
        updater.discardHeld()
        updater.discardHeld()
        #expect(world.discards == ["staged 0.8.0"])
        world.hasQuiet = true
        await updater.step()
        #expect(world.stageCalls == ["0.8.0", "0.8.0"] && world.installs == ["staged 0.8.0"])
    }

    @Test func anUpdateStagedAfterItWasCancelledIsDiscarded() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.ready(updater)
        world.duringStage = { withUnsafeCurrentTask { $0?.cancel() } }
        await Task { await updater.step() }.value
        #expect(world.stageCalls == ["0.8.0"] && world.installs.isEmpty && world.discards == ["staged 0.8.0"])
    }

    @Test func aDownloadThatFailsAsItIsCancelledIsNoAttempt() async throws {
        for error in [UpdateError.cancelled, URLError(.cancelled)] as [any Error] {
            let world = try AutomaticUpdateWorld()
            defer { world.remove() }
            let updater = world.updater()
            world.ready(updater)
            world.stageError = error
            world.duringStage = { withUnsafeCurrentTask { $0?.cancel() } }
            await Task { await updater.step() }.value
            #expect(world.defaults.data(forKey: AutomaticUpdateKeys.attempts) == nil)
            (world.stageError, world.duringStage) = (nil, {})
            await updater.step()
            #expect(world.stageCalls == ["0.8.0", "0.8.0"] && world.installs == ["staged 0.8.0"])
        }
    }
}
