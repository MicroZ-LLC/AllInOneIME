import Foundation
import Testing

struct PackWaitsForQuietReproTests {
    @Test func aPackThatArrivesWhileTheUserTypesChangesNothingBeforeTenQuietMinutes() throws {
        let report = try PackSwitchChild.run("arrives-while-typing")
        #expect(report["versionWhileTyping"] == "1.0.0", "the pack changed under the user's keys: \(report)")
        #expect(report["rimeStoppedWhileTyping"] == "false", "Rime was stopped under the user's keys: \(report)")
        #expect(report["keysThatCameOutAsLetters"] == "0", "keys typed while the pack arrived are no pinyin: \(report)")
        #expect(report["versionBeforeTenQuietMinutes"] == "1.0.0", "the pack changed before ten quiet minutes: \(report)")
        #expect(report.seconds("changedAfterTheLastKey") >= 600, "the folder or Rime changed too early: \(report)")
        #expect(report["versionAtTheEnd"] == "1.1.0", "the new pack never went in: \(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "Rime did not load the new pack exactly once: \(report)")
    }

    static let scenes = (name: "ArrivesWhileTyping", swift: #"""
    import Foundation

    @MainActor
    enum ArrivesWhileTyping {
        static let all: [String: Scene] = ["arrives-while-typing": run]

        static func run() async throws {
            Stage.rime.readyAfter["1.1.0"] = 15
            try Stage.start()
            try await Stage.pass(10)
            let watch = Watch()
            for _ in 0..<2 { try await key(watch) }
            try await Stage.until("the new pack arrives, or the update asks whether anybody types") {
                watch.look()
                return watch.changedAt != nil || Stage.updates.asks > 0
            }
            for _ in 0..<28 { try await key(watch) }
            let lastKey = Stage.updates.lastKey
            report("versionWhileTyping", Stage.version)
            report("rimeStoppedWhileTyping", Stage.rime.loads.count > 1)
            report("keysThatCameOutAsLetters", User.letters)
            try await Stage.pass(lastKey + 590 - Stage.now) { watch.look() }
            report("versionBeforeTenQuietMinutes", Stage.version)
            try await Stage.pass(until: "the new pack is in") {
                watch.look()
                return Stage.state == "installed 1.1.0" && !Stage.packs.isTransferring
            }
            report("changedAfterTheLastKey", watch.changed(after: lastKey))
            report("versionAtTheEnd", Stage.version)
            report("loads", Stage.rime.loads.map(\.version).joined(separator: " "))
        }

        private static func key(_ watch: Watch) async throws {
            User.types()
            try await Stage.pass(10) { watch.look() }
        }
    }
    """#)
}
