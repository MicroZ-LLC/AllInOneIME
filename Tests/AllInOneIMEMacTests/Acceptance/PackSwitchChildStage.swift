enum PackSwitchStage {
    static let swift = #"""
    import AllInOneIMECore
    import Combine
    import Foundation

    typealias Scene = @MainActor () async throws -> Void

    struct Missed: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    @main
    enum PackSwitchMain {
        @MainActor static func main() {
            let home = Places.home.resolvingSymlinksInPath().path
            guard home.contains("pack-switch-home-"), Places.packs.resolvingSymlinksInPath().path.hasPrefix(home),
                  let scene = scenes[CommandLine.arguments.dropFirst().first ?? ""] else {
                print("FAIL no such scene, or not in the home of the test: \(home), \(Places.packs.path)")
                exit(3)
            }
            Task { @MainActor in
                do {
                    Stage.begin()
                    try await scene()
                    report("finished", true)
                    exit(0)
                } catch {
                    print("FAIL \(error)")
                    fflush(stdout)
                    exit(4)
                }
            }
            while true { RunLoop.main.run(mode: .default, before: .distantFuture) }
        }
    }

    func report(_ key: String, _ value: Any) {
        print("REPORT \(key)=\(value)")
        fflush(stdout)
    }

    @MainActor
    enum Stage {
        static let pack = LanguagePack.chinesePinyin
        static let new = "1.1.0"
        static let archive = PackShelf.archive(new)
        static var packs: LanguagePackManager { LanguagePackManager.shared }
        static var rime: RimeService { RimeService.shared }
        static var updates: UpdateController { UpdateController.shared }
        static var now: TimeInterval { ChildClock.shared.now }
        static var version: String { version(of: pack) }
        static var state: String { state(of: pack) }
        static func version(of pack: LanguagePack) -> String { LanguagePackStore().installed(pack)?.version ?? "none" }
        static func state(of pack: LanguagePack) -> String { name(packs.state(pack)) }
        static var statesShown: String { shown.joined(separator: ", ") }
        private static var shown: [String] = []
        private static var watching: AnyCancellable?

        static func begin() {
            packs.library = PackShelf.library()
            watching = packs.$states.dropFirst().sink { states in
                let state = states[pack.id].map { name($0) } ?? "as on disk"
                if shown.last != state { shown.append(state) }
                Trace.add("Settings shows: \(state)")
            }
        }

        static func start(offering version: String = new, types: Bool = true) throws {
            try PackShelf.install("1.0.0")
            try PackShelf.offer(version, types: types)
            packs.launch()
        }

        static func name(_ state: LanguagePackManager.State) -> String {
            switch state {
            case .notInstalled: "not installed"
            case .downloading: "downloading"
            case let .installed(record): "installed \(record.version)"
            case let .failed(text): "failed: \(text)"
            }
        }

        static func until(_ what: String, _ done: () -> Bool) async throws {
            let end = ContinuousClock.now + .seconds(60)
            while !done() {
                guard ContinuousClock.now < end else { throw Missed("not in a minute: \(what)") }
                try await Task.sleep(nanoseconds: 2_000_000)
            }
        }

        static func pass(_ seconds: TimeInterval, by step: TimeInterval = 10, _ look: () -> Void = {}) async throws {
            var left = seconds
            while left > 0 {
                let before = Trace.count
                let woken = ChildClock.shared.advance(by: min(step, left))
                left -= step
                if woken > 0 { try await until("the task the clock woke goes on") { Trace.count != before } }
                try await calm()
                look()
            }
        }

        static func pass(until what: String, by step: TimeInterval = 10, _ done: () -> Bool) async throws {
            let end = ContinuousClock.now + .seconds(60)
            while !done() {
                guard ContinuousClock.now < end else { throw Missed("not in \(Int(now - 100_000)) s of the clock: \(what)") }
                try await pass(step, by: step)
            }
        }

        static func calm() async throws {
            var (seen, still) = (Trace.count, 0)
            while still < 3 {
                await Task.detached(priority: .utility) {}.value
                try await Task.sleep(nanoseconds: 1_000_000)
                still = Trace.count == seen ? still + 1 : 0
                seen = Trace.count
            }
        }

        static func rest() async throws { try await Task.sleep(nanoseconds: 300_000_000) }

        static func theEnd() async throws {
            var still = 0
            try await pass(until: "nothing is under way any more", by: 1) {
                still = packs.isTransferring ? 0 : still + 1
                return still > 20
            }
            try await rest()
        }

        static func files(in folder: URL = LanguagePackStore().folder(pack)) -> [String] {
            let files = FileManager.default
            return (files.enumerator(atPath: folder.path)?.compactMap { $0 as? String } ?? []).sorted().map { name in
                let about = try? files.attributesOfItem(atPath: folder.appendingPathComponent(name).path)
                let changed = (about?[.modificationDate] as? NSDate)?.timeIntervalSinceReferenceDate ?? 0
                return "\(name) \(about?[.systemFileNumber] ?? 0) \(about?[.size] ?? 0) \(changed)"
            }
        }

        static func keeps(_ name: String) -> Bool {
            FileManager.default.fileExists(atPath: Places.packs.appendingPathComponent(".zh-pinyin.\(name)").path)
        }

        static func sixHoursPass() throws {
            let file = Places.packs.appendingPathComponent(".zh-pinyin.autoupdate.json")
            guard var kept = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any],
                  let failed = kept["failed"] as? Double else { throw Missed("no record of the pack that failed") }
            kept["failed"] = failed - 7 * 3600
            try JSONSerialization.data(withJSONObject: kept).write(to: file)
        }

        static func downloadsUntilTheUserIsBack(_ look: () -> Void = {}) async throws {
            User.isAway()
            ShelfProtocol.hold(archive)
            try await pass(30)
            try await until("the download begins") { ShelfProtocol.waits(for: archive) }
            report("transfersWhileItDownloads", packs.isTransferring)
            User.types()
            let asked = updates.asks
            ShelfProtocol.release(archive)
            try await until("the update asks again before the switch") {
                look()
                return updates.asks > asked || rime.loads.count > 1
            }
            try await calm()
        }

        static var others: String {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: Places.packs.path)) ?? []
            return names.filter { $0 != pack.id }.sorted().joined(separator: " ")
        }
    }

    @MainActor
    enum User {
        private(set) static var letters = 0

        static func types() {
            Stage.updates.lastKey = Stage.now
            guard !Stage.rime.takesKeys else { return }
            letters += 1
            Trace.add("a key came out as a letter")
        }

        static func isAway() { Stage.updates.lastKey = Stage.now - 3600 }
    }

    @MainActor
    final class Watch {
        private let files = Stage.files()
        private let loads = Stage.rime.loads.count
        private(set) var changedAt: TimeInterval?

        func look() {
            guard changedAt == nil, Stage.files() != files || Stage.rime.loads.count != loads else { return }
            changedAt = Stage.now
            Trace.add("the pack folder or Rime is not what it was")
        }

        func changed(after start: TimeInterval) -> TimeInterval { changedAt.map { $0 - start } ?? .infinity }
    }
    """#
}
