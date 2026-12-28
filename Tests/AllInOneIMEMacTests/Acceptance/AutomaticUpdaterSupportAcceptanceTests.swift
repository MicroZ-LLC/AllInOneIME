import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

@MainActor
final class AutomaticUpdateWorld {
    let suite = "allinoneime-auto-update-\(UUID().uuidString)"
    let defaults: UserDefaults
    var config: Config? = Config.default
    var date = Date(timeIntervalSince1970: 1_800_000_000)
    var uptime: TimeInterval = 100_000
    var lastKey: TimeInterval = 0
    var hasQuiet = true
    var inPlace = true
    var offer: UpdateManifest?
    var stageCalls: [String] = []
    var installs: [String] = []
    var discards: [String] = []
    var duringStage: () -> Void = {}
    var stageError: (any Error)?
    var installError: (any Error)?
    var duringInstall: () -> Void = {}
    var held = false
    var waiting: [CheckedContinuation<Void, Never>] = []

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        config?.checkForUpdates = true
        config?.installsUpdates = true
        offer = try AutomaticUpdateWorld.manifest("0.8.0")
    }

    static func manifest(_ version: String, share: Int? = nil) throws -> UpdateManifest {
        var manifest = try UpdateInstallTests.manifest(version: version, build: "1")
        manifest.share = share
        return manifest
    }

    func updater() -> AutomaticUpdater<String> {
        let updater = AutomaticUpdater<String>(defaults: defaults) { manifest in try await self.stage(manifest) }
        updater.config = { self.config }
        updater.now = { self.date }
        updater.uptime = { self.uptime }
        updater.inPlace = { self.inPlace }
        updater.offer = { self.offer }
        updater.quiet = { self.hasQuiet ? UpdateQuiet(lastKey: self.lastKey) : nil }
        updater.discard = { self.discards.append($0) }
        updater.install = { staged, _ in
            self.duringInstall()
            self.installs.append(staged)
            if let error = self.installError { throw error }
        }
        return updater
    }

    private func stage(_ manifest: UpdateManifest) async throws -> String {
        stageCalls.append(manifest.version)
        if held { await withCheckedContinuation { waiting.append($0) } }
        duringStage()
        if let stageError { throw stageError }
        return "staged \(manifest.version)"
    }

    func release() {
        held = false
        waiting.forEach { $0.resume() }
        waiting = []
    }

    func advance(_ seconds: TimeInterval) {
        date += seconds
        uptime += seconds
    }

    func tell(_ updater: AutomaticUpdater<String>) -> String? {
        UIText.$scopedLanguage.withValue("en") { updater.takeNotice() }
    }

    func ready(_ updater: AutomaticUpdater<String>) {
        _ = tell(updater)
        advance(24 * 3600 + 1)
    }

    func remove() {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }
}

private let day: TimeInterval = 24 * 3600

@MainActor
struct UpdateReminderRhythmAcceptanceTests {
    @MainActor
    private final class Rhythm {
        let fixture: UpdateNoticeTests.Fixture
        let poster: UpdateNoticeTests.FakePoster
        let notifier: UpdateNotifier
        var date = Date(timeIntervalSince1970: 1_800_000_000)

        init(_ permission: UpdateNoticePermission = .allowed, answer: Bool = true) throws {
            fixture = try UpdateNoticeTests.Fixture(config: "{}")
            poster = UpdateNoticeTests.FakePoster(permission, answer: answer)
            notifier = fixture.notifier(poster)
            notifier.now = { self.date }
        }

        func found(_ version: String, after seconds: TimeInterval = 0) async -> Bool {
            date += seconds
            guard let manifest = try? UpdateNoticeTests.manifest(version) else {
                Issue.record("no manifest for \(version)")
                return false
            }
            return await notifier.found(manifest, availability: .available, installable: true)
        }
    }

    @Test func remindsAfterThreeDaysThenEverySeven() async throws {
        let rhythm = try Rhythm()
        defer { rhythm.fixture.remove() }
        #expect(await rhythm.found("0.8.0"))
        for wait in [3 * day, 7 * day, 7 * day] {
            #expect(!(await rhythm.found("0.8.0", after: wait - 1)))
            #expect(await rhythm.found("0.8.0", after: 1))
        }
        #expect(rhythm.poster.posted.map(\.version) == ["0.8.0", "0.8.0", "0.8.0", "0.8.0"])
    }

    @Test func aNewerVersionStartsOver() async throws {
        let rhythm = try Rhythm()
        defer { rhythm.fixture.remove() }
        #expect(await rhythm.found("0.8.0"))
        #expect(await rhythm.found("0.8.0", after: 3 * day))
        #expect(await rhythm.found("0.8.1", after: 60))
        #expect(!(await rhythm.found("0.8.1", after: 3 * day - 1)))
        #expect(await rhythm.found("0.8.1", after: 1))
    }

    @Test func theUsersOwnCheckCountsAsAReminder() async throws {
        let rhythm = try Rhythm()
        defer { rhythm.fixture.remove() }
        rhythm.notifier.shown(try UpdateNoticeTests.manifest("0.8.0"), availability: .available)
        #expect(!(await rhythm.found("0.8.0", after: 3 * day - 1)))
        #expect(await rhythm.found("0.8.0", after: 1))
    }

    @Test func nothingAfterDontShowAgain() async throws {
        let rhythm = try Rhythm()
        defer { rhythm.fixture.remove() }
        #expect(await rhythm.found("0.8.0"))
        try rhythm.notifier.respond(.dontShowAgain)
        #expect(!(await rhythm.found("0.8.0", after: 30 * day)))
        #expect(!(await rhythm.found("0.8.1", after: 30 * day)))
        #expect(rhythm.poster.posted.count == 1)
    }

    @Test func nothingWithoutPermission() async throws {
        for permission in [UpdateNoticePermission.denied, .notAsked] {
            let rhythm = try Rhythm(permission, answer: false)
            defer { rhythm.fixture.remove() }
            #expect(!(await rhythm.found("0.8.0")))
            #expect(!(await rhythm.found("0.8.0", after: 30 * day)))
            #expect(rhythm.poster.posted.isEmpty)
        }
    }
}

@MainActor
struct TellAgainAcceptanceTests {
    private let told = "AllInOneIME now installs its updates by itself, while you aren't typing. To turn that off: Settings → General."
    private let updated = "AllInOneIME updated itself to 0.7.9. Release notes: Settings → General."

    @Test func theLineIsGivenOnceMore() throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        #expect(world.tell(updater) == told)
        #expect(world.tell(updater) == nil)
        updater.tellAgain()
        #expect(world.defaults.object(forKey: AutomaticUpdateKeys.told) == nil)
        #expect(world.tell(updater) == told)
        #expect(world.tell(updater) == nil)
    }

    @Test func nothingIsStagedUntilADayAfterTheSecondTelling() async throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        world.ready(updater)
        updater.tellAgain()
        await updater.step()
        #expect(world.stageCalls.isEmpty)
        world.advance(2 * day)
        await updater.step()
        #expect(world.stageCalls.isEmpty)
        #expect(world.tell(updater) == told)
        world.advance(day - 1)
        await updater.step()
        #expect(world.stageCalls.isEmpty && world.installs.isEmpty)
        world.advance(1)
        await updater.step()
        #expect(world.stageCalls == ["0.8.0"] && world.installs == ["staged 0.8.0"])
    }

    @Test func theUpdatedItselfLineIsNotGivenAgain() throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        #expect(world.tell(updater) == told)
        world.defaults.set("0.7.9", forKey: AutomaticUpdateKeys.installing)
        updater.started(running: "0.7.9")
        #expect(world.tell(updater) == updated)
        updater.tellAgain()
        #expect(world.tell(updater) == told)
        #expect(world.tell(updater) == nil)
    }

    @Test func anUpdatedItselfLineNotYetTakenStays() throws {
        let world = try AutomaticUpdateWorld()
        defer { world.remove() }
        let updater = world.updater()
        #expect(world.tell(updater) == told)
        world.defaults.set("0.7.9", forKey: AutomaticUpdateKeys.installing)
        updater.started(running: "0.7.9")
        updater.tellAgain()
        #expect(world.tell(updater) == updated)
        #expect(world.tell(updater) == told)
    }
}
