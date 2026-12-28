import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

@MainActor
struct UpdateNoticeTests {
    @MainActor
    final class FakePoster: UpdateNoticePoster {
        var state: UpdateNoticePermission
        var answer: Bool
        var asked = 0
        var posted: [UpdateNotice] = []
        var whileAsked: () -> Void = {}
        var whilePosting: () -> Void = {}

        init(_ state: UpdateNoticePermission = .allowed, answer: Bool = true) {
            self.state = state
            self.answer = answer
        }

        func permission() async -> UpdateNoticePermission {
            whileAsked()
            return state
        }

        func askPermission() async -> Bool {
            asked += 1
            state = answer ? .allowed : .denied
            return answer
        }

        func post(_ notice: UpdateNotice) async {
            posted.append(notice)
            whilePosting()
        }

        func withdraw(_ kinds: [UpdateNotice.Kind], _ version: String) {
            posted.removeAll { $0.version == version && kinds.contains($0.kind) }
        }
    }

    final class Fixture {
        let folder = TestScratch.temporary("update-notice-\(UUID().uuidString)", isDirectory: true)
        let suite = "allinoneime-update-notice-\(UUID().uuidString)"
        var configURL: URL { folder.appendingPathComponent("config.json") }

        init(config: String) throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(config.utf8).write(to: configURL)
        }

        var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

        @MainActor
        func notifier(_ poster: FakePoster) -> UpdateNotifier {
            UpdateNotifier(poster: poster, defaults: defaults, configURL: configURL)
        }

        func remove() {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
    }

    static func manifest(_ version: String) throws -> UpdateManifest {
        try UpdateInstallTests.manifest(version: version, build: "1")
    }

    @Test func aNewerVersionIsToldOnce() async throws {
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster()
        let notifier = fixture.notifier(poster)
        let first = try Self.manifest("0.7.1")
        #expect(await notifier.found(first, availability: .available, installable: true))
        #expect(poster.posted.map(\.version) == ["0.7.1"] && poster.posted[0].kind == .available)
        #expect(notifier.lastNotified == "0.7.1")
        #expect(!(await notifier.found(first, availability: .available, installable: true)))
        let restarted = fixture.notifier(poster)
        #expect(!(await restarted.found(first, availability: .available, installable: true)))
        #expect(poster.posted.count == 1)
        #expect(!(await restarted.found(try Self.manifest("0.7.0.1"), availability: .available, installable: true)))
        #expect(await restarted.found(try Self.manifest("0.7.2"), availability: .available, installable: true))
        #expect(poster.posted.map(\.version) == ["0.7.1", "0.7.2"] && restarted.lastNotified == "0.7.2")
    }

    @Test func notWhenOffOrNotInstallable() async throws {
        let manifest = try Self.manifest("0.7.1")
        for config in [#"{"checkForUpdates": false}"#, #"{"notifiesUpdates": false}"#,
                       #"{"checkForUpdates": false, "notifiesUpdates": true}"#, #"{"provider": "#] {
            let fixture = try Fixture(config: config)
            defer { fixture.remove() }
            let poster = FakePoster(.notAsked)
            #expect(!(await fixture.notifier(poster).found(manifest, availability: .available, installable: true)), "\(config)")
            #expect(poster.posted.isEmpty && poster.asked == 0, "\(config)")
        }
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster(.notAsked)
        let notifier = fixture.notifier(poster)
        for availability in [UpdateAvailability.upToDate, .needsNewerSystem] {
            #expect(!(await notifier.found(manifest, availability: availability, installable: true)))
        }
        #expect(!(await notifier.found(manifest, availability: .available, installable: false)))
        #expect(poster.posted.isEmpty && poster.asked == 0 && notifier.lastNotified == nil)
    }

    @Test func dontShowAgainTurnsItOff() async throws {
        let fixture = try Fixture(config: #"{"provider": "anthropic", "aKeyOfALaterVersion": 1}"#)
        defer { fixture.remove() }
        let poster = FakePoster()
        let notifier = fixture.notifier(poster)
        #expect(await notifier.found(try Self.manifest("0.7.1"), availability: .available, installable: true))
        try notifier.respond(.dontShowAgain)
        let config = try Config.load(from: fixture.configURL)
        #expect(!config.notifiesUpdates && config.checkForUpdates && config.provider == .anthropic)
        let file = try JSONSerialization.jsonObject(with: Data(contentsOf: fixture.configURL)) as? [String: Any]
        #expect(file?["notifiesUpdates"] as? Bool == false && file?["aKeyOfALaterVersion"] as? Int == 1)
        #expect(!(await notifier.found(try Self.manifest("0.7.2"), availability: .available, installable: true)))
        #expect(poster.posted.map(\.version) == ["0.7.1"])
        try Config.change(at: fixture.configURL) { $0.notifiesUpdates = true }
        #expect(await notifier.found(try Self.manifest("0.7.2"), availability: .available, installable: true))
    }

    @Test func updateStartsTheInstall() async throws {
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster()
        let notifier = fixture.notifier(poster)
        var installs = 0, opened = 0
        notifier.install = { installs += 1; return "0.7.1" }
        notifier.openAbout = { opened += 1 }
        try notifier.respond(.open)
        #expect(opened == 1 && installs == 0)
        try notifier.respond(.update)
        #expect(installs == 1 && opened == 1)
        await notifier.installFailed("0.7.1")
        await notifier.installFailed("0.7.1")
        #expect(poster.posted == [.failed("0.7.1")])
        try notifier.respond(.update)
        let next = fixture.notifier(poster)
        await next.restarted(after: nil)
        await next.restarted(after: UpdateResult(from: "0.7.0", to: "0.7.1", ok: false, error: "it didn't start"))
        #expect(poster.posted == [.failed("0.7.1"), .failed("0.7.1")])
        try notifier.respond(.update)
        await fixture.notifier(poster).restarted(after: UpdateResult(from: "0.7.0", to: "0.7.1", ok: true))
        notifier.install = { nil }
        try notifier.respond(.update)
        await notifier.installFailed("0.7.1")
        await fixture.notifier(poster).restarted(after: UpdateResult(from: "0.7.0", to: "0.7.1", ok: false, error: "it didn't start"))
        #expect(poster.posted.count == 2)
    }

    @Test func permissionIsAskedAtTheFirstPost() async throws {
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster(.notAsked, answer: true)
        let notifier = fixture.notifier(poster)
        await notifier.restarted(after: nil)
        #expect(!(await notifier.found(try Self.manifest("0.7.1"), availability: .needsNewerSystem, installable: true)))
        #expect(poster.asked == 0)
        #expect(await notifier.found(try Self.manifest("0.7.1"), availability: .available, installable: true))
        #expect(poster.asked == 1 && poster.posted.count == 1)
        #expect(await notifier.found(try Self.manifest("0.7.2"), availability: .available, installable: true))
        #expect(poster.asked == 1 && poster.posted.count == 2)
    }

    @Test func deniedPostsNothing() async throws {
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster(.notAsked, answer: false)
        let notifier = fixture.notifier(poster)
        let manifest = try Self.manifest("0.7.1")
        #expect(!(await notifier.found(manifest, availability: .available, installable: true)))
        #expect(!(await notifier.found(manifest, availability: .available, installable: true)))
        #expect(poster.asked == 1 && poster.posted.isEmpty && notifier.lastNotified == nil)
        notifier.install = { "0.7.1" }
        try notifier.respond(.update)
        await notifier.installFailed("0.7.1")
        #expect(poster.posted.isEmpty)
        poster.state = .allowed
        #expect(await notifier.found(manifest, availability: .available, installable: true))
        #expect(poster.asked == 1 && poster.posted.map(\.version) == ["0.7.1"])
    }

    @Test func aForgottenVersionLeavesNoNotice() async throws {
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster()
        let notifier = fixture.notifier(poster)
        #expect(await notifier.found(try Self.manifest("0.9.0"), availability: .available, installable: true))
        notifier.forgetBetas()
        #expect(poster.posted.isEmpty && notifier.lastNotified == nil)
        #expect(await notifier.found(try Self.manifest("0.8.1"), availability: .available, installable: true))
        #expect(poster.posted.map(\.version) == ["0.8.1"])
    }

    @Test func aVersionForgottenWhileItIsToldLeavesNoNotice() async throws {
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster()
        let notifier = fixture.notifier(poster)
        let beta = try Self.manifest("0.9.0")
        poster.whileAsked = { notifier.forgetBetas() }
        #expect(!(await notifier.found(beta, availability: .available, installable: true)))
        #expect(poster.posted.isEmpty && notifier.lastNotified == nil)
        poster.whileAsked = {}
        poster.whilePosting = { notifier.forgetBetas() }
        #expect(!(await notifier.found(beta, availability: .available, installable: true)))
        #expect(poster.posted.isEmpty && notifier.lastNotified == nil)
        fixture.defaults.set(true, forKey: UpdateNotifier.offersBetaKey)
        notifier.install = { "0.9.0" }
        try notifier.respond(.update)
        await notifier.installFailed("0.9.0")
        #expect(poster.posted.isEmpty)
        poster.whilePosting = {}
        #expect(await notifier.found(beta, availability: .available, installable: true))
    }

    @Test func aReplacedOfferKeepsItsFailure() async throws {
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster()
        let notifier = fixture.notifier(poster)
        #expect(await notifier.found(try Self.manifest("0.8.1"), availability: .available, installable: true))
        notifier.install = { "0.8.1" }
        try notifier.respond(.update)
        poster.whilePosting = { notifier.forgetOffer() }
        await notifier.installFailed("0.8.1")
        #expect(poster.posted == [.failed("0.8.1")] && notifier.lastNotified == nil)
        poster.whilePosting = {}
        #expect(await notifier.found(try Self.manifest("0.9.0"), availability: .available, installable: true))
        #expect(poster.posted.map(\.version) == ["0.8.1", "0.9.0"])
    }

    @Test func leavingBetaWithdrawsEveryFailedBetaButNoStableOne() async throws {
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster()
        let notifier = fixture.notifier(poster)
        for (version, isBeta) in [("0.8.1", false), ("0.9.0", true), ("0.9.1", true)] {
            fixture.defaults.set(isBeta, forKey: UpdateNotifier.offersBetaKey)
            notifier.forgetOffer()
            #expect(await notifier.found(try Self.manifest(version), availability: .available, installable: true))
            notifier.install = { version }
            try notifier.respond(.update)
            await notifier.installFailed(version)
        }
        notifier.forgetOffer()
        #expect(poster.posted == [.failed("0.8.1"), .failed("0.9.0"), .failed("0.9.1")])
        fixture.notifier(poster).forgetBetas()
        #expect(poster.posted == [.failed("0.8.1")])
    }

    @Test func theUsersOwnCheckCountsAsTold() async throws {
        let fixture = try Fixture(config: "{}")
        defer { fixture.remove() }
        let poster = FakePoster()
        let notifier = fixture.notifier(poster)
        notifier.shown(try Self.manifest("0.7.1"), availability: .available)
        notifier.shown(try Self.manifest("0.7.0.1"), availability: .available)
        notifier.shown(try Self.manifest("9.0"), availability: .needsNewerSystem)
        #expect(notifier.lastNotified == "0.7.1")
        #expect(!(await notifier.found(try Self.manifest("0.7.1"), availability: .available, installable: true)))
        #expect(await notifier.found(try Self.manifest("0.7.2"), availability: .available, installable: true))
    }

    @Test func theTextIsInTheInterfaceLanguage() async throws {
        let manifest = try Self.manifest("0.7.1")
        #expect(UpdateNotice.summary(of: manifest, language: "en") == "One-click updates.")
        #expect(UpdateNotice.summary(of: manifest, language: "zh-Hans") == "一键更新。")
        #expect(UpdateNotice.summary(of: manifest, language: "zh-Hant") == "一键更新。")
        #expect(UpdateNotice.summary(of: manifest, language: "ja") == nil)
        var bare = manifest
        bare.summary = ["en": " "]
        #expect(UpdateNotice.summary(of: bare, language: "en") == nil)
        UIText.$scopedLanguage.withValue("en") {
            #expect(UpdateNotice.available(manifest) == UpdateNotice(kind: .available, version: "0.7.1", title: "AllInOneIME 0.7.1 is available",
                                                                    body: "One-click updates."))
            #expect(UpdateNotice.available(bare).body == "Update now to get the latest fixes.")
            #expect(UpdateNotice.failed("0.7.1").title == "Couldn't update to 0.7.1")
        }
        UIText.$scopedLanguage.withValue("zh-Hans") {
            #expect(UpdateNotice.available(manifest).title == "AllInOneIME 0.7.1 可以更新了" && UpdateNotice.available(manifest).body == "一键更新。")
            #expect(UpdateNotice.available(bare).body == "现在更新，获得最新的修正。")
        }
    }
}
