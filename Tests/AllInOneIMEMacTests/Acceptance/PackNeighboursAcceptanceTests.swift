import Foundation
import Testing

struct PackNeighboursAcceptanceTests {
    @Test(arguments: ["ko-hangul", "hi-phonetic"], ["waits", "is-on-trial"])
    func aDownloadOfAnotherPackNeitherStopsTheSilentUpdateNorWaitsForIt(pack: String, chinese: String) throws {
        let report = try PackSwitchChild.run("download-\(pack)-while-chinese-\(chinese)")
        #expect(report["otherMeanwhile"] == "installed 1.0.0", "\(report)")
        #expect(report["other"] == "installed 1.0.0", "\(report)")
        #expect(report["done"] == "1", "\(report)")
        expectTheChineseUpdate(report, chinese)
    }

    @Test(arguments: ["ko-hangul", "hi-phonetic"], ["waits", "is-on-trial"])
    func aRemovalOfAnotherPackNeitherStopsTheSilentUpdateNorWaitsForIt(pack: String, chinese: String) throws {
        let report = try PackSwitchChild.run("remove-\(pack)-while-chinese-\(chinese)")
        #expect(report["otherMeanwhile"] == "not installed", "\(report)")
        #expect(report["otherOnDiskMeanwhile"] == "none", "the removal waited for the Chinese pack: \(report)")
        #expect(report["other"] == "not installed", "\(report)")
        expectTheChineseUpdate(report, chinese)
    }

    private func expectTheChineseUpdate(_ report: PackSwitchChild.Report, _ chinese: String) {
        #expect(report["chineseMeanwhile"] == (chinese == "waits" ? "1.0.0" : "1.1.0"), "the test missed its moment: \(report)")
        #expect(report["chinese"] == "installed 1.1.0", "\(report)")
        #expect(report["downloadsOfTheChinesePack"] == "1", "the Chinese pack was downloaded again: \(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "\(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    static let scenes = (name: "Neighbours", swift: #"""
    import AllInOneIMECore
    import Foundation

    @MainActor
    enum Neighbours {
        static let all = [LanguagePack.koreanHangul, LanguagePack.hindiPhonetic].reduce(into: [:]) { (scenes: inout [String: Scene], other) in
            scenes["download-\(other.id)-while-chinese-waits"] = { try await whileChineseWaits(other) { try await download(other) } }
            scenes["download-\(other.id)-while-chinese-is-on-trial"] = { try await whileChineseIsOnTrial(other) { try await download(other) } }
            scenes["remove-\(other.id)-while-chinese-waits"] = { try await whileChineseWaits(other, installed: true) { remove(other) } }
            scenes["remove-\(other.id)-while-chinese-is-on-trial"] = { try await whileChineseIsOnTrial(other, installed: true) { remove(other) } }
        }
        private static var done = 0

        private static func download(_ other: LanguagePack) async throws {
            Stage.packs.download(other) { done += 1 }
            try await Stage.until("\(other.id) is in while the clock stands still") { Stage.version(of: other) == "1.0.0" && done > 0 }
        }

        private static func remove(_ other: LanguagePack) { Stage.packs.remove(other) }

        private static func whileChineseWaits(_ other: LanguagePack, installed: Bool = false, _ act: () async throws -> Void) async throws {
            try prepare(other, installed)
            try await Stage.downloadsUntilTheUserIsBack()
            User.types()
            try await acts(other, act)
        }

        private static func whileChineseIsOnTrial(_ other: LanguagePack, installed: Bool = false, _ act: () async throws -> Void) async throws {
            Stage.rime.readyAfter[Stage.new] = 60
            try prepare(other, installed)
            User.isAway()
            try await Stage.pass(30)
            try await Stage.until("the new Chinese pack is on trial") { Stage.rime.loaded == Stage.new }
            try await Stage.calm()
            try await acts(other, act)
        }

        private static func prepare(_ other: LanguagePack, _ installed: Bool) throws {
            if installed { try PackShelf.install("1.0.0", of: other) } else { try PackShelf.offer("1.0.0", of: other) }
            try Stage.start()
        }

        private static func acts(_ other: LanguagePack, _ act: () async throws -> Void) async throws {
            try await act()
            report("chineseMeanwhile", Stage.version)
            report("otherMeanwhile", Stage.state(of: other))
            report("otherOnDiskMeanwhile", Stage.version(of: other))
            try await Stage.pass(until: "the new Chinese pack is in, its silent update goes on") { Stage.state == "installed 1.1.0" && !Stage.packs.isTransferring }
            try await Stage.theEnd()
            report("chinese", Stage.state)
            report("other", Stage.state(of: other))
            report("downloadsOfTheChinesePack", ShelfProtocol.asked(Stage.archive))
            report("loads", Stage.rime.loads.map(\.version).joined(separator: " "))
            report("transfers", Stage.packs.isTransferring)
            report("done", done)
        }
    }
    """#)
}
