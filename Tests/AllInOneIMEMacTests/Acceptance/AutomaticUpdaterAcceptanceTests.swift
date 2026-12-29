import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

private struct Broken: Error {}

private let day: TimeInterval = 24 * 3600

@MainActor
struct AutomaticUpdaterAcceptanceTests {
    @Test func theTellingComesOnceAndOnlyWhenEnabledAndInPlace() throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        let enabled = world.config
        world.config?.installsUpdates = false
        #expect(world.tell(updater) == nil)
        world.config = enabled
        world.config?.checkForUpdates = false
        #expect(world.tell(updater) == nil)
        world.config = nil
        #expect(world.tell(updater) == nil)
        world.config = enabled
        world.inPlace = false
        #expect(world.tell(updater) == nil)
        #expect(world.defaults.object(forKey: AutomaticUpdateKeys.told) == nil)
        world.inPlace = true
        let line = try #require(world.tell(updater))
        #expect(line.contains("Settings") && line.contains("General"))
        #expect(world.defaults.object(forKey: AutomaticUpdateKeys.told) as? Date == world.date)
        world.advance(30 * day)
        #expect(world.tell(updater) == nil && world.tell(world.updater()) == nil)
    }

    @Test func nothingIsStagedBeforeADayAfterTheTelling() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        await updater.step()
        #expect(world.stageCalls.isEmpty)
        _ = world.tell(updater)
        world.advance(day - 1)
        await updater.step()
        #expect(world.stageCalls.isEmpty && world.installs.isEmpty)
        world.advance(1)
        await updater.step()
        #expect(world.stageCalls == ["0.8.0"] && world.installs == ["staged 0.8.0"])
    }

    @Test func aToldDateInTheFutureIsCorrectedToNow() throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.defaults.set(world.date + 30 * day, forKey: AutomaticUpdateKeys.told)
        let manifest = try #require(world.offer)
        #expect(!updater.mayInstall(manifest))
        #expect(world.defaults.object(forKey: AutomaticUpdateKeys.told) as? Date == world.date)
        world.advance(day)
        #expect(updater.mayInstall(manifest))
    }

    @Test func noOfferNotInPlaceOrNoConfigDoesNothing() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.ready(updater)
        let offer = world.offer
        let config = world.config
        world.offer = nil
        await updater.step()
        world.offer = offer
        world.inPlace = false
        await updater.step()
        world.inPlace = true
        world.config = nil
        await updater.step()
        let manifest = try #require(offer)
        #expect(!updater.mayInstall(manifest))
        world.config = config
        world.config?.installsUpdates = false
        await updater.step()
        #expect(world.stageCalls.isEmpty && world.installs.isEmpty)
        #expect(updater.reminds(manifest))
        world.config = config
        #expect(!updater.reminds(manifest))
        await updater.step()
        #expect(world.installs == ["staged 0.8.0"])
    }

    @Test func theShareDecides() async throws {
        for (share, included) in [(Int?.none, true), (100, true), (0, false)] {
            let world = try AutomaticUpdateWorld()
            defer { world.remove() }
            let updater = world.updater()
            world.ready(updater)
            let manifest = try AutomaticUpdateWorld.manifest("0.8.0", share: share)
            world.offer = manifest
            #expect(updater.includes(manifest) == included && updater.mayInstall(manifest) == included)
            await updater.step()
            #expect(world.installs.count == (included ? 1 : 0) && world.stageCalls.count == (included ? 1 : 0))
            world.config?.installsUpdates = false
            #expect(updater.reminds(manifest) == included)
        }
    }

    @Test func theShareNumberIsMadeOnceAndIsNotTheInstallID() throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        world.defaults.set("0123456789abcdef", forKey: "installID")
        let manifest = try AutomaticUpdateWorld.manifest("0.8.0", share: 50)
        let first = world.updater().includes(manifest)
        let number = try #require(world.defaults.string(forKey: AutomaticUpdateKeys.number))
        #expect(!number.isEmpty && number != "0123456789abcdef")
        for _ in 0..<5 { #expect(world.updater().includes(manifest) == first) }
        #expect(world.defaults.string(forKey: AutomaticUpdateKeys.number) == number)
        #expect(first == UpdateShare.includes(50, version: "0.8.0", number: number))
    }

    @Test func typingDuringStagingWaitsForQuietWithoutStagingAgain() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.ready(updater)
        world.duringStage = { world.lastKey = world.uptime }
        await updater.step()
        #expect(world.stageCalls == ["0.8.0"] && world.installs.isEmpty)
        world.advance(599)
        await updater.step()
        world.hasQuiet = false
        world.advance(1)
        await updater.step()
        #expect(world.installs.isEmpty)
        world.hasQuiet = true
        await updater.step()
        #expect(world.stageCalls == ["0.8.0"] && world.installs == ["staged 0.8.0"] && world.discards.isEmpty)
    }

    @Test func anOfferWithdrawnDuringOrAfterStagingIsNotInstalled() async throws {
        for during in [true, false] {
            let world = try AutomaticUpdateWorld()
            defer { world.remove() }
            let updater = world.updater()
            world.ready(updater)
            if during {
                world.duringStage = { world.offer = nil }
            } else {
                world.lastKey = world.uptime
            }
            await updater.step()
            world.offer = nil
            world.advance(3600)
            await updater.step()
            #expect(world.stageCalls == ["0.8.0"] && world.installs.isEmpty, "during: \(during)")
        }
    }

    @Test func aReplacedOfferDiscardsTheOldAndStagesTheNew() async throws {
        for during in [true, false] {
            let world = try AutomaticUpdateWorld()
            defer { world.remove() }
            let updater = world.updater()
            world.ready(updater)
            let newer = try AutomaticUpdateWorld.manifest("0.8.1")
            if during {
                world.duringStage = { world.offer = newer }
            } else {
                world.lastKey = world.uptime
            }
            await updater.step()
            #expect(world.installs.isEmpty, "during: \(during)")
            world.duringStage = {}
            world.offer = newer
            world.advance(3600)
            await updater.step()
            #expect(world.stageCalls == ["0.8.0", "0.8.1"] && world.discards == ["staged 0.8.0"], "during: \(during)")
            #expect(world.installs == ["staged 0.8.1"], "during: \(during)")
        }
    }

    @Test func turningItOffDuringStagingStopsTheInstall() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.ready(updater)
        world.duringStage = { world.config?.installsUpdates = false }
        await updater.step()
        world.advance(3600)
        await updater.step()
        #expect(world.stageCalls == ["0.8.0"] && world.installs.isEmpty)
    }

    @Test func twoStepsAtOnceStageOnce() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.ready(updater)
        world.held = true
        let first = Task { await updater.step() }
        for _ in 0..<1000 where world.waiting.isEmpty { await Task.yield() }
        let second = Task { await updater.step() }
        for _ in 0..<1000 { await Task.yield() }
        let calls = world.stageCalls
        world.release()
        await first.value
        await second.value
        #expect(calls == ["0.8.0"])
        #expect(world.stageCalls == ["0.8.0"] && world.installs == ["staged 0.8.0"])
    }

    @Test func theAttemptIsCountedBeforeInstallAndNothingFollows() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.ready(updater)
        let manifest = try #require(world.offer)
        var installing: String?
        var allowedAgain = true
        world.duringInstall = {
            installing = world.defaults.string(forKey: AutomaticUpdateKeys.installing)
            allowedAgain = world.updater().mayInstall(manifest)
        }
        await updater.step()
        #expect(world.installs == ["staged 0.8.0"] && installing == "0.8.0" && !allowedAgain)
        world.advance(3 * day)
        world.offer = try AutomaticUpdateWorld.manifest("0.8.1")
        await updater.step()
        #expect(world.stageCalls == ["0.8.0"] && world.installs.count == 1)
    }

    @Test func aThrowingInstallIsDiscardedAndCountedOnce() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.ready(updater)
        let manifest = try #require(world.offer)
        world.installError = Broken()
        for round in 1...3 {
            #expect(!updater.reminds(manifest), "round \(round)")
            await updater.step()
            #expect(world.installs.count == round && world.discards.count == round, "round \(round)")
            #expect(world.defaults.object(forKey: AutomaticUpdateKeys.installing) == nil)
            await updater.step()
            #expect(world.stageCalls.count == round, "round \(round)")
            world.advance(day + 1)
        }
        await updater.step()
        #expect(world.stageCalls.count == 3 && world.installs.count == 3 && updater.reminds(manifest))
    }

    @Test func threeFailedStagesAreTheLast() async throws {
        let errors: [any Error] = [Broken(), UpdateError.hashMismatch]
        for error in errors {
            let world = try AutomaticUpdateWorld()
            defer { world.remove() }
            let updater = world.updater()
            world.ready(updater)
            let manifest = try #require(world.offer)
            world.stageError = error
            for round in 1...3 {
                #expect(!updater.reminds(manifest), "\(error) \(round)")
                await updater.step()
                world.advance(day - 1)
                await updater.step()
                #expect(world.stageCalls.count == round, "\(error) \(round)")
                world.advance(2)
            }
            world.advance(30 * day)
            await updater.step()
            #expect(world.stageCalls.count == 3 && world.installs.isEmpty && updater.reminds(manifest), "\(error)")
            world.stageError = nil
            world.offer = try AutomaticUpdateWorld.manifest("0.8.1")
            await updater.step()
            #expect(world.installs == ["staged 0.8.1"], "\(error)")
        }
    }

    @Test func networkErrorsWaitADayButDoNotCount() async throws {
        let errors: [UpdateError] = [.unreachable("allinoneime.com"), .http(status: 503, file: "update.zip"), .cancelled]
        for error in errors {
            let world = try AutomaticUpdateWorld()
            defer { world.remove() }
            let updater = world.updater()
            world.ready(updater)
            let manifest = try #require(world.offer)
            world.stageError = error
            for round in 1...5 {
                await updater.step()
                world.advance(day - 1)
                await updater.step()
                #expect(world.stageCalls.count == round, "\(error) \(round)")
                world.advance(2)
            }
            #expect(!updater.reminds(manifest), "\(error)")
            world.stageError = nil
            await updater.step()
            #expect(world.installs == ["staged 0.8.0"], "\(error)")
        }
    }

    @Test func startedTellsOfItsOwnUpdateOnceAlsoAfterARestart() throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        _ = world.tell(world.updater())
        world.defaults.set("0.8.0", forKey: AutomaticUpdateKeys.installing)
        world.updater().started(running: "0.8.0")
        #expect(world.defaults.object(forKey: AutomaticUpdateKeys.installing) == nil)
        world.updater().started(running: "0.8.0")
        let line = try #require(world.tell(world.updater()))
        #expect(line.contains("0.8.0") && line.contains("Settings") && line.contains("General"))
        #expect(world.tell(world.updater()) == nil)
    }

    @Test func startedInAnotherVersionTellsNothing() throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        _ = world.tell(updater)
        updater.started(running: "0.7.0")
        #expect(world.tell(updater) == nil)
        world.defaults.set("0.8.0", forKey: AutomaticUpdateKeys.installing)
        updater.started(running: "0.7.0")
        #expect(world.defaults.object(forKey: AutomaticUpdateKeys.installing) == nil)
        #expect(world.tell(updater) == nil)
    }
}
