import Foundation
import Testing

struct KoreanHindiPackUpdateTurnsAcceptanceTests {
    private static let updated = "1.1.0 installed 1.1.0"
    private static let gone = "none not installed"
    static let pairs = ["zh-pinyin-while-ko-hangul", "zh-pinyin-while-hi-phonetic", "ko-hangul-while-hi-phonetic", "hi-phonetic-while-ko-hangul"]
    static let stops = ["waits-zh-pinyin", "downloads-zh-pinyin", "is-on-trial-zh-pinyin", "waits-ko-hangul", "downloads-ko-hangul"]

    @Test(arguments: pairs, ["waits", "downloads"]) func aDownloadOfOnePackLeavesTheUpdateOfAnotherAlone(pair: String, moment: String) throws {
        let report = try PackSwitchChild.run("download-\(pair)-\(moment)")
        #expect(report["otherMeanwhile"] == Self.updated, "\(report)")
        #expect(report["other"] == Self.updated, "\(report)")
        #expect(report["done"] == "1", "\(report)")
        #expect(report["downloadsOfTheOther"] == "1", "\(report)")
        expectTheUpdateGoesOn(report)
    }

    @Test(arguments: pairs, ["waits", "downloads"]) func aRemovalOfOnePackLeavesTheUpdateOfAnotherAlone(pair: String, moment: String) throws {
        let report = try PackSwitchChild.run("remove-\(pair)-\(moment)")
        #expect(report["otherMeanwhile"] == Self.gone, "the removal waits for the update of another pack: \(report)")
        #expect(report["other"] == Self.gone, "\(report)")
        expectTheUpdateGoesOn(report)
    }

    private func expectTheUpdateGoesOn(_ report: PackSwitchChild.Report) {
        #expect(report["before"] == "true", "the test missed its moment: \(report)")
        #expect(report["meanwhile"] == "true", "the update of the other pack was stopped: \(report)")
        #expect(report["updating"] == Self.updated, "the update did not end in its round: \(report)")
        #expect(report["downloadsOfTheUpdating"] == "1", "\(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test(arguments: ["ko-hangul", "hi-phonetic"]) func aDownloadDuringTheChineseTrialLeavesEveryPackUpdatedInTheSameRound(pack: String) throws {
        let report = try PackSwitchChild.run("download-on-the-chinese-trial-\(pack)")
        #expect(report["meanwhile"] == Self.updated, "the click waits for the Chinese pack: \(report)")
        #expect(report["done"] == "1", "\(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "\(report)")
        for one in ["zh-pinyin", "ko-hangul", "hi-phonetic"] {
            #expect(report[one] == Self.updated, "\(report)")
            #expect(report["\(one).downloads"] == "1", "\(report)")
        }
    }

    @Test(arguments: ["download", "remove"], stops) func thePacksAfterAStoppedOneStillGetTheirTurn(act: String, stop: String) throws {
        let report = try PackSwitchChild.run("\(act)-stops-it-while-it-\(stop)")
        #expect(report["before"] == "true", "the test missed its moment: \(report)")
        #expect(report["stopped"] == (act == "remove" ? Self.gone : Self.updated), "\(report)")
        #expect(report["done"] == (act == "remove" ? "0" : "1"), "\(report)")
        #expect(report["next"] == (stop.hasSuffix("zh-pinyin") ? "\(Self.updated), \(Self.updated)" : Self.updated),
                "a pack after the stopped one did not get its turn: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    static let scenes = (name: "KoreanHindiTurns", swift: #"""
    import AllInOneIMECore
    import Foundation

    @MainActor
    enum KoreanHindiTurns {
        static let all: [String: Scene] = {
            var scenes: [String: Scene] = [:]
            let (chinese, korean, hindi) = (LanguagePack.chinesePinyin, LanguagePack.koreanHangul, LanguagePack.hindiPhonetic)
            for act in Act.allCases {
                for (other, updating) in [(chinese, korean), (chinese, hindi), (korean, hindi), (hindi, korean)] {
                    for moment in [Moment.waits, .downloads] {
                        scenes["\(act.rawValue)-\(other.id)-while-\(updating.id)-\(moment.rawValue)"] = {
                            try await beside(act, on: other, while: updating, moment)
                        }
                    }
                }
                for (pack, moments) in [(chinese, Moment.allCases), (korean, [.waits, .downloads])] {
                    for moment in moments {
                        scenes["\(act.rawValue)-stops-it-while-it-\(moment.rawValue)-\(pack.id)"] = { try await stopped(act, pack, moment) }
                    }
                }
            }
            for pack in [korean, hindi] { scenes["download-on-the-chinese-trial-\(pack.id)"] = { try await downloadOnTheChineseTrial(pack) } }
            return scenes
        }()

        enum Act: String, CaseIterable { case download, remove }
        enum Moment: String, CaseIterable {
            case waits, downloads
            case isOnTrial = "is-on-trial"
        }

        private static var done = 0

        private static func about(_ pack: LanguagePack) -> String { "\(Stage.version(of: pack)) \(Stage.state(of: pack))" }
        private static func archive(_ pack: LanguagePack) -> String { PackShelf.archive(Stage.new, of: pack) }

        private static func prepare(_ packs: [LanguagePack]) throws {
            for pack in packs {
                try PackShelf.install("1.0.0", of: pack)
                try PackShelf.offer(Stage.new, of: pack)
            }
        }

        private static func launch(until moment: Moment, of pack: LanguagePack) async throws {
            if moment == .waits { User.types() } else { User.isAway() }
            if moment == .downloads { ShelfProtocol.hold(archive(pack)) }
            if moment == .isOnTrial { Stage.rime.readyAfter[Stage.new] = 60 }
            Stage.packs.launch()
            try await Stage.pass(30)
            try await Stage.until("\(pack.id) \(moment.rawValue)") { isAt(moment, pack) }
            try await Stage.calm()
            report("before", isAt(moment, pack))
        }

        private static func isAt(_ moment: Moment, _ pack: LanguagePack) -> Bool {
            switch moment {
            case .waits: Stage.updates.asks > 0 && Stage.version(of: pack) == "1.0.0" && ShelfProtocol.asked(archive(pack)) == 0
            case .downloads: ShelfProtocol.waits(for: archive(pack))
            case .isOnTrial: Stage.rime.loaded == Stage.new
            }
        }

        private static func perform(_ act: Act, on pack: LanguagePack) {
            switch act {
            case .download: Stage.packs.download(pack) { done += 1 }
            case .remove: Stage.packs.remove(pack)
            }
        }

        private static func theRoundEnds() async throws {
            User.isAway()
            try await Stage.pass(180)
            try await Stage.theEnd()
            report("done", done)
            report("transfers", Stage.packs.isTransferring)
        }

        private static func beside(_ act: Act, on other: LanguagePack, while updating: LanguagePack, _ moment: Moment) async throws {
            try PackShelf.install("1.0.0", of: other)
            try prepare([updating])
            try await launch(until: moment, of: updating)
            if act == .download { try PackShelf.offer(Stage.new, of: other) }
            perform(act, on: other)
            if act == .download { try await Stage.pass(until: "the click is answered", by: 1) { done > 0 } }
            report("otherMeanwhile", about(other))
            try await Stage.calm()
            report("meanwhile", isAt(moment, updating))
            ShelfProtocol.release(archive(updating))
            try await theRoundEnds()
            report("other", about(other))
            report("updating", about(updating))
            report("downloadsOfTheOther", ShelfProtocol.asked(archive(other)))
            report("downloadsOfTheUpdating", ShelfProtocol.asked(archive(updating)))
        }

        private static func stopped(_ act: Act, _ pack: LanguagePack, _ moment: Moment) async throws {
            let line = Array(LanguagePack.catalog.drop { $0 != pack })
            try prepare(line)
            try await launch(until: moment, of: pack)
            perform(act, on: pack)
            if moment == .downloads {
                try await Stage.until("the silent download is over") { !ShelfProtocol.waits(for: archive(pack)) || ShelfProtocol.asked(archive(pack)) > 1 }
                ShelfProtocol.release(archive(pack))
            }
            if act == .download { try await Stage.pass(until: "the click is answered", by: 1) { done > 0 } }
            try await theRoundEnds()
            report("stopped", about(pack))
            report("next", line.dropFirst().map(about).joined(separator: ", "))
        }

        private static func downloadOnTheChineseTrial(_ pack: LanguagePack) async throws {
            try prepare(LanguagePack.catalog)
            try await launch(until: .isOnTrial, of: .chinesePinyin)
            perform(.download, on: pack)
            try await Stage.until("\(pack.id) is in while the clock stands still") { done > 0 }
            report("meanwhile", about(pack))
            try await theRoundEnds()
            for one in LanguagePack.catalog {
                report(one.id, about(one))
                report("\(one.id).downloads", ShelfProtocol.asked(archive(one)))
            }
            report("loads", Stage.rime.loads.map(\.version).joined(separator: " "))
        }
    }
    """#)
}
