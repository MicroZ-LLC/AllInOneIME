import Foundation
import Testing

@Suite(.serialized)
struct BetaChannelTests {
    @Test(arguments: ["beta-switch", "beta-file", "beta-restart", "beta-checking", "beta-downloading", "beta-staged", "beta-large",
                       "beta-joining", "beta-notice", "beta-replaced", "beta-pulled-early", "beta-command", "beta-unreachable"])
    func theSwitchDecidesWhichUpdateIsOffered(way: String) throws {
        let report = try ControllerOffMainChild.run(way)
        for (name, held) in report.sorted(by: { $0.key < $1.key }) { #expect(held == "true", "\(way), \(name): \(report)") }
        #expect(report["done"] == "true")
    }
}

enum BetaChannelHarness {
    static let swift = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import AppKit
    import CryptoKit

    final class BetaFeedStub: URLProtocol, @unchecked Sendable {
        private static let lock = NSLock()
        nonisolated(unsafe) private static var files: [String: Data] = [:]
        nonisolated(unsafe) private static var held: Set<String> = []
        nonisolated(unsafe) private static var requests: [String] = []

        static func serve(_ name: String, _ data: Data?) { lock.withLock { files[name] = data } }
        static func hold(_ name: String) { lock.withLock { _ = held.insert(name) } }
        static func release(_ name: String) { lock.withLock { _ = held.remove(name) } }
        static func asked(_ name: String) -> Bool { lock.withLock { requests.contains(name) } }
        static func forgetRequests() { lock.withLock { requests = [] } }

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        private var stopped = false

        override func stopLoading() { Self.lock.withLock { stopped = true } }

        override func startLoading() {
            guard let url = request.url else { return }
            Self.lock.withLock { Self.requests.append(url.lastPathComponent) }
            answer(url)
        }

        private func answer(_ url: URL) {
            let name = url.lastPathComponent
            guard !Self.lock.withLock({ stopped }) else { return }
            guard !Self.lock.withLock({ Self.held.contains(name) }) else {
                return DispatchQueue.global().asyncAfter(deadline: .now() + 0.005) { self.answer(url) }
            }
            let data = Self.lock.withLock { Self.files[name] }
            guard let answer = HTTPURLResponse(url: url, statusCode: data == nil ? 404 : 200, httpVersion: "HTTP/1.1",
                                               headerFields: ["Content-Length": String(data?.count ?? 0)]) else { return }
            client?.urlProtocol(self, didReceive: answer, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data ?? Data())
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    @MainActor
    final class QuietPoster: UpdateNoticePoster {
        var waits = false
        var asked = 0
        var posted: [String] = []

        func permission() async -> UpdateNoticePermission {
            asked += 1
            while waits { try? await Task.sleep(nanoseconds: 2_000_000) }
            return .allowed
        }

        func askPermission() async -> Bool { true }
        func post(_ notice: UpdateNotice) async { posted.append(notice.version) }
        func withdraw(_ version: String) { posted.removeAll { $0 == version } }
    }

    @MainActor
    enum BetaChannelRound {
        static let updates = UpdateController.shared
        static let poster = QuietPoster()
        static let key = Curve25519.Signing.PrivateKey()
        static let notes = "https://example.com/releases/tag/v"
        static let base = "http://127.0.0.1/beta-channel/"
        static let archive = Data("not an update".utf8)
        static let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? "/nonexistent")

        static func serve(_ file: String, _ version: String) throws {
            let fields: [String: Any] = [
                "schema": 1, "version": version, "build": "9", "minimumSystemVersion": "14.0", "url": base + "update.zip",
                "notesURL": notes + version, "sha256": SHA256.hash(data: archive).map { String(format: "%02x", $0) }.joined(), "size": archive.count,
            ]
            let data = try JSONSerialization.data(withJSONObject: fields)
            BetaFeedStub.serve(file, data)
            BetaFeedStub.serve(file + ".sig", Data(try key.signature(for: data).base64EncodedString().utf8))
        }

        static func write(beta: Bool, padding: Int = 0) throws {
            let url = Config.defaultURL
            guard url.path.hasPrefix(home.path) else { exit(4) }
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var config = Config.default
            (config.betaUpdates, config.installsUpdates) = (beta, false)
            try config.write(to: url)
            guard padding > 0 else { return }
            try (Data(contentsOf: url) + Data(repeating: 0x20, count: padding)).write(to: url, options: .atomic)
        }

        static func choose(beta: Bool, padding: Int = 0) throws {
            try write(beta: beta, padding: padding)
            updates.channelChanged()
        }

        static func settles(_ done: () -> Bool) -> Bool { OffMain.pump(15, until: done) }

        static func offers(_ version: String) -> Bool { settles { updates.task == nil && updates.available?.version == version } }

        static func isUpToDate() -> Bool { settles { updates.task == nil && updates.state == .upToDate } && updates.available == nil }

        static func run(_ way: String) {
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.accessory)
            let suite = "allinoneime-beta-\(UUID().uuidString)"
            guard let defaults = UserDefaults(suiteName: suite) else { exit(3) }
            defer { defaults.removePersistentDomain(forName: suite) }
            do {
                try prepare(defaults)
                switch way {
                case "beta-switch": try switching()
                case "beta-file": try editingTheFile()
                case "beta-restart": try restarting()
                case "beta-staged": try leavingOnceStaged()
                case "beta-large": try checkingWithALargeFile()
                case "beta-joining": try joiningWhileDownloading()
                case "beta-notice": try clickingAnOldNotice()
                case "beta-replaced": try replacingABeta()
                case "beta-pulled-early": try pullingABetaBeingTold()
                case "beta-command": try leavingDuringTheCommand()
                case "beta-checking": try whileChecking()
                case "beta-downloading": try whileDownloading()
                case "beta-unreachable": try leavingOffline()
                default: exit(3)
                }
                OffMain.say("done", true)
            } catch {
                print("FAIL \(error)")
                exit(3)
            }
        }

        static func prepare(_ defaults: UserDefaults) throws {
            updates.checksInBackground = false
            updates.defaults = defaults
            updates.notifier = UpdateNotifier(poster: poster, defaults: defaults)
            updates.locations = .test(root: home.appendingPathComponent("updates", isDirectory: true))
            updates.updatesInPlace = true
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [BetaFeedStub.self]
            guard let stable = URL(string: base + "stable.json"), let beta = URL(string: base + "beta.json") else { exit(3) }
            updates.updater = Updater(manifestURL: stable, publicKey: key.publicKey.rawRepresentation, configuration: configuration,
                                      currentVersion: "0.8.0", allowsLocalHTTP: true)
            updates.betaManifestURL = beta
            try serve("stable.json", "0.8.0")
            try serve("beta.json", "0.9.0")
            try write(beta: false)
            LiveConfig.parsedAnew = UpdateController.configParsed
        }

        static var threw: Bool?

        static func throwsError(_ work: @escaping @MainActor () async throws -> Void) -> Bool {
            threw = nil
            Task { @MainActor in
                do {
                    try await work()
                    threw = false
                } catch {
                    threw = true
                }
            }
            return settles { threw != nil } && threw == true
        }

        static var staged: [String] {
            (try? FileManager.default.contentsOfDirectory(atPath: updates.locations.work.path))?.filter { $0.hasPrefix("update-") } ?? []
        }

        static func switching() throws {
            updates.check(userInitiated: true)
            OffMain.say("off.upToDate", isUpToDate())
            OffMain.say("off.betaNotAsked", !BetaFeedStub.asked("beta.json"))
            try choose(beta: true)
            OffMain.say("on.offered", offers("0.9.0"))
            OffMain.say("on.notified", updates.notifier.lastNotified == "0.9.0")
            OffMain.say("on.page", updates.available.map { updates.downloadPage(for: $0).absoluteString } == notes + "0.9.0")
            BetaFeedStub.forgetRequests()
            try choose(beta: false)
            OffMain.say("left.gone", updates.available == nil)
            OffMain.say("left.upToDate", isUpToDate())
            OffMain.say("left.betaNotAsked", !BetaFeedStub.asked("beta.json"))
            OffMain.say("left.forgotten", updates.notifier.lastNotified == nil)
            try serve("stable.json", "0.8.1")
            updates.check(userInitiated: false)
            OffMain.say("stable.offered", offers("0.8.1"))
            OffMain.say("stable.page", updates.available.map { updates.downloadPage(for: $0) } == UpdateController.releasesPage)
        }

        static func editingTheFile() throws {
            try choose(beta: true)
            OffMain.say("on.offered", offers("0.9.0"))
            BetaFeedStub.hold("stable.json")
            try write(beta: false)
            _ = LiveConfig.current
            OffMain.say("edited.withdrawn", settles { updates.state == .idle })
            BetaFeedStub.release("stable.json")
            OffMain.say("edited.checked", isUpToDate())
        }

        static func restarting() throws {
            LiveConfig.parsedAnew = {}
            try choose(beta: true)
            OffMain.say("on.offered", offers("0.9.0"))
            updates.state = .idle
            updates.showRemembered()
            OffMain.say("on.remembered", updates.available?.version == "0.9.0")
            poster.posted = ["0.9.0"]
            try write(beta: false)
            updates.state = .idle
            updates.showRemembered()
            OffMain.say("left.gone", updates.state == .idle && updates.remembered == nil)
            OffMain.say("left.notTold", poster.posted.isEmpty && updates.notifier.lastNotified == nil)
            try choose(beta: true)
            OffMain.say("again.offered", offers("0.9.0"))
            try write(beta: false)
            OffMain.say("left.notInstalled", updates.install() == nil)
            OffMain.say("left.checked", isUpToDate())
            OffMain.say("left.notDownloaded", !BetaFeedStub.asked("update.zip"))
        }

        static func whileChecking() throws {
            for (beta, end) in [(true, "0.9.0"), (false, "")] {
                BetaFeedStub.forgetRequests()
                BetaFeedStub.hold("stable.json")
                updates.check(userInitiated: false)
                OffMain.say("\(beta).asked", settles { BetaFeedStub.asked("stable.json") })
                try choose(beta: beta)
                BetaFeedStub.release("stable.json")
                OffMain.say("\(beta).followed", beta ? offers(end) : isUpToDate())
            }
        }

        static func whileDownloading() throws {
            try choose(beta: true)
            OffMain.say("on.offered", offers("0.9.0"))
            BetaFeedStub.serve("update.zip", archive)
            BetaFeedStub.hold("update.zip")
            OffMain.say("install.started", updates.install() == "0.9.0")
            OffMain.say("install.downloads", settles { BetaFeedStub.asked("update.zip") })
            OffMain.say("install.folder", staged.count == 1)
            try choose(beta: false)
            OffMain.say("left.upToDate", isUpToDate())
            OffMain.say("left.removed", settles { staged.isEmpty })
            OffMain.say("left.notAgain", updates.install() == nil)
        }

        static func joiningWhileDownloading() throws {
            try serve("stable.json", "0.8.1")
            updates.check(userInitiated: true)
            OffMain.say("stable.offered", offers("0.8.1"))
            BetaFeedStub.serve("update.zip", archive)
            BetaFeedStub.hold("update.zip")
            OffMain.say("install.started", updates.install() == "0.8.1")
            OffMain.say("install.downloads", settles { BetaFeedStub.asked("update.zip") })
            try choose(beta: true)
            updates.notifier.defaults.set("0.8.1", forKey: UpdateNotifier.installingKey)
            BetaFeedStub.hold("stable.json")
            OffMain.say("joined.goesOn", updates.state.manifest?.version == "0.8.1" && !BetaFeedStub.asked("beta.json"))
            BetaFeedStub.release("update.zip")
            OffMain.say("joined.failed", settles { if case .failed(_, let m?) = updates.state { m.version == "0.8.1" } else { false } })
            OffMain.say("joined.told", settles { poster.posted == ["0.8.1"] })
            BetaFeedStub.release("stable.json")
            OffMain.say("joined.offered", offers("0.9.0"))
        }

        static func clickingAnOldNotice() throws {
            var opened = 0
            updates.notifier.openAbout = { opened += 1 }
            updates.notifier.install = { updates.install() }
            try serve("stable.json", "0.8.1")
            try choose(beta: true)
            OffMain.say("on.offered", offers("0.9.0"))
            updates.respond(.update, version: nil)
            OffMain.say("earlier.opens", opened == 1 && updates.task == nil)
            updates.respond(.update, version: "0.8.1")
            OffMain.say("stable.opens", opened == 2 && updates.task == nil && updates.available?.version == "0.9.0")
            try choose(beta: false)
            OffMain.say("left.offered", offers("0.8.1"))
            updates.respond(.update, version: "0.9.0")
            OffMain.say("old.opens", opened == 3 && updates.task == nil && updates.available?.version == "0.8.1")
            BetaFeedStub.hold("update.zip")
            updates.respond(.update, version: "0.8.1")
            OffMain.say("offered.installs", opened == 3 && updates.task != nil)
        }

        static func replacingABeta() throws {
            for version in ["0.8.1", "0.9.1"] {
                try serve("stable.json", "0.8.0")
                try serve("beta.json", "0.9.0")
                try choose(beta: true)
                OffMain.say("\(version).before", offers("0.9.0"))
                poster.posted = ["0.9.0"]
                BetaFeedStub.serve("beta.json", nil)
                try serve("stable.json", version)
                updates.check(userInitiated: true)
                OffMain.say("\(version).offered", offers(version))
                OffMain.say("\(version).told", poster.posted.isEmpty && updates.notifier.lastNotified == version)
            }
        }

        static func pullingABetaBeingTold() throws {
            poster.waits = true
            try write(beta: true)
            updates.check(userInitiated: false)
            OffMain.say("on.asked", settles { poster.asked == 1 })
            BetaFeedStub.serve("beta.json", nil)
            try serve("stable.json", "0.8.1")
            updates.check(userInitiated: false)
            OffMain.say("pulled.offered", offers("0.8.1") && settles { poster.asked == 2 })
            poster.waits = false
            OffMain.say("pulled.told", settles { updates.notifier.lastNotified == "0.8.1" })
            _ = OffMain.pump(0.2)
            OffMain.say("pulled.onlyStable", poster.posted == ["0.8.1"] && updates.notifier.lastNotified == "0.8.1")
        }

        static func leavingOnceStaged() throws {
            let padding = Int(LiveConfig.parsedOnKeyBytes) + 1
            try choose(beta: true, padding: padding)
            OffMain.say("on.offered", offers("0.9.0"))
            OffMain.say("on.installs", !throwsError { try await updates.confirmChannel() } && threw == false)
            LiveConfig.parsedAnew = {}
            try write(beta: false, padding: padding)
            OffMain.say("left.readLater", LiveConfig.latest.settled == false)
            let manifest = updates.state.manifest
            OffMain.say("left.noPage", !throwsError {
                if let manifest, await updates.settledDownloadPage(for: manifest) == nil { return }
                throw UpdateError.cancelled
            })
            OffMain.say("left.notInstalled", throwsError { try await updates.confirmChannel() })
            try choose(beta: true, padding: padding)
            OffMain.say("again.offered", offers("0.9.0"))
            try write(beta: false, padding: padding)
            _ = updates.install()
            OffMain.say("again.upToDate", isUpToDate())
            OffMain.say("again.notDownloaded", !BetaFeedStub.asked("update.zip"))
        }

        static func checkingWithALargeFile() throws {
            for (name, reachable) in [("online", true), ("offline", false)] {
                let padding = Int(LiveConfig.parsedOnKeyBytes) + 1
                try choose(beta: true, padding: padding)
                OffMain.say("\(name).offered", offers("0.9.0"))
                BetaFeedStub.forgetRequests()
                if !reachable { BetaFeedStub.serve("stable.json", nil) }
                try write(beta: false, padding: padding)
                updates.check(userInitiated: false)
                OffMain.say("\(name).withdrawn", settles { updates.task == nil && updates.state == (reachable ? .upToDate : .idle) })
                OffMain.say("\(name).betaNotAsked", !BetaFeedStub.asked("beta.json"))
            }
        }

        static func leavingDuringTheCommand() throws {
            let folder = updates.locations.work.appendingPathComponent("update-0.9.0-command", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let staged = UpdateStaging.Staged(folder: folder, payload: UpdatePayload(inputMethod: folder, settingsApp: folder))
            let updater = updates.updater, beta = updates.betaManifestURL
            for on in [true, false] {
                try write(beta: on)
                let stopped = throwsError {
                    _ = try UpdateCommands.keep(staged, of: try await updater.latest(beta: beta), [])
                }
                OffMain.say("\(on).installs", threw != nil && stopped != on)
                OffMain.say("\(on).folder", FileManager.default.fileExists(atPath: folder.path) == on)
            }
        }

        static func leavingOffline() throws {
            try choose(beta: true)
            OffMain.say("on.offered", offers("0.9.0"))
            BetaFeedStub.serve("stable.json", nil)
            try choose(beta: false)
            OffMain.say("left.failed", settles { if case .failed(_, nil) = updates.state { true } else { false } })
            OffMain.say("left.gone", updates.available == nil && updates.install() == nil)
            updates.showRemembered()
            OffMain.say("restarted.gone", updates.available == nil)
        }
    }
    """#
}
