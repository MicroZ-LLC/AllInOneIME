import Foundation
import Testing

struct KoreanHindiPackUpdateAcceptanceTests {
    static let packs = ["ko-hangul", "hi-phonetic"]
    static let moments = ["while-it-waits", "while-it-downloads", "as-the-files-go-in", "as-the-fields-are-told"]

    @Test(arguments: packs) func aPackAloneIsUpdatedAfterTheStartAndAfterEachLaterCheck(pack: String) throws {
        let report = try PackSwitchChild.run("alone-\(pack)")
        #expect(report["requestsBeforeThirtySeconds"] == "0", "\(report)")
        #expect(report["versionAfterTheStart"] == "1.1.0", "\(report)")
        #expect(report["stateAfterTheStart"] == "installed 1.1.0", "\(report)")
        #expect(report["toldAfterTheStart"] == "1.1.0 installed 1.1.0", "open fields are told once, when the new version is in: \(report)")
        for check in ["1.2.0", "1.3.0"] {
            #expect(report["versionAfterTheCheckFor\(check)"] == check, "\(report)")
            #expect(report["stateAfterTheCheckFor\(check)"] == "installed \(check)", "\(report)")
            #expect(report["toldAfterTheCheckFor\(check)"] == "\(check) installed \(check)", "\(report)")
        }
        #expect(report["loads"] == "0", "Rime was deployed for a pack that is not Rime's: \(report)")
        #expect(report["trials"] == "0", "\(report)")
        #expect(report["chinese"] == "none", "\(report)")
        #expect(report["others"] == pack, "something is left of the updates: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test func allThreePacksAreUpdatedAndOnlyTheChineseOneIsTried() throws {
        let report = try PackSwitchChild.run("all-three")
        #expect(report["zh-pinyin"] == "1.1.0 installed 1.1.0", "\(report)")
        #expect(report["ko-hangul"] == "1.1.0 installed 1.1.0", "\(report)")
        #expect(report["hi-phonetic"] == "1.1.0 installed 1.1.0", "\(report)")
        #expect(report["loads"] == "1.0.0 1.1.0", "\(report)")
        #expect(report["trials"].hasSuffix("1.1.0"), "the new Chinese pack went in without its trial: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test func aChinesePackThatFailsItsTrialKeepsNoOtherPackBack() throws {
        let report = try PackSwitchChild.run("all-three-and-the-chinese-one-does-not-type")
        #expect(report["loads"] == "1.0.0 1.1.0 1.0.0", "the test needs a Chinese pack that fails its trial: \(report)")
        #expect(report["zh-pinyin"] == "1.0.0 installed 1.0.0", "\(report)")
        #expect(report["ko-hangul"] == "1.1.0 installed 1.1.0", "\(report)")
        #expect(report["hi-phonetic"] == "1.1.0 installed 1.1.0", "\(report)")
    }

    @Test(arguments: packs, ["from-the-start", "from-the-download-on"])
    func nothingChangesUntilNobodyHasTypedForTenMinutes(pack: String, typing: String) throws {
        let report = try PackSwitchChild.run("typing-\(typing)-\(pack)")
        #expect(report["whileTyping"] == "1.0.0 installed 1.0.0", "\(report)")
        #expect(report["beforeTenQuietMinutes"] == "1.0.0 installed 1.0.0", "\(report)")
        #expect(report["toldBeforeTenQuietMinutes"] == "", "\(report)")
        #expect(report.seconds("changedAfterTheLastKey") >= 600, "\(report)")
        #expect(report.seconds("changedAfterTheLastKey") <= 720, "\(report)")
        #expect(report["atTheEnd"] == "1.1.0 installed 1.1.0", "\(report)")
    }

    @Test(arguments: packs, ["updates-switched-off", "no-checks-in-the-background", "not-the-installed-app"])
    func whereNoUpdateIsWantedNobodyIsAskedAndNothingChanges(pack: String, why: String) throws {
        let report = try PackSwitchChild.run("\(why)-\(pack)")
        #expect(report["requests"] == "0", "\(report)")
        #expect(report["changed"] == "false", "\(report)")
        #expect(report["told"] == "", "\(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test(arguments: packs) func theSwitchTurnedOffWhileThePackWaitsStopsIt(pack: String) throws {
        let report = try PackSwitchChild.run("switched-off-while-it-waits-\(pack)")
        #expect(report["requestsAfterwards"] == "0", "\(report)")
        #expect(report["changed"] == "false", "\(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test(arguments: packs) func aPackThatIsNotInstalledIsNeverDownloaded(pack: String) throws {
        let report = try PackSwitchChild.run("only-\(pack)-is-installed")
        for other in ["zh-pinyin", "ko-hangul", "hi-phonetic"] {
            #expect(report[other] == (other == pack ? "1.1.0 installed 1.1.0" : "none not installed"), "\(report)")
            #expect(report["\(other).downloads"] == (other == pack ? "1" : "0"), "\(report)")
        }
    }

    @Test func withNoPackAtAllThereIsNoRequest() throws {
        let report = try PackSwitchChild.run("no-pack-at-all")
        #expect(report["requests"] == "0", "\(report)")
        #expect(report["others"] == "", "\(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test(arguments: packs, moments) func aPackRemovedDuringItsUpdateIsGoneAndStaysGone(pack: String, moment: String) throws {
        let report = try PackSwitchChild.run("remove-\(moment)-\(pack)")
        expectTheMoment(report, moment)
        #expect(report["rightAfterTheCall"] == "not installed", "Settings still shows the pack that was removed: \(report)")
        #expect(report["atTheEnd"] == "none not installed", "the pack is still there, or came back: \(report)")
        #expect(report["afterTheNextChecks"] == "none not installed", "the pack came back: \(report)")
        #expect(report["requestsAfterwards"] == "0", "the removed pack still asks the library: \(report)")
        #expect(report["others"] == "", "something is left of the update: \(report)")
        #expect(report["tables"] == "false", "the removed pack still types: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test(arguments: packs) func aPackRemovedWhileTheChinesePackIsOnTrialIsGoneAndTheChineseOneIsIn(pack: String) throws {
        let report = try PackSwitchChild.run("remove-on-the-chinese-trial-\(pack)")
        #expect(report[pack] == "none not installed", "\(report)")
        #expect(report["zh-pinyin"] == "1.1.0 installed 1.1.0", "\(report)")
        #expect(report["\(pack).afterTheNextCheck"] == "none not installed", "\(report)")
        let other = pack == "ko-hangul" ? "hi-phonetic" : "ko-hangul"
        #expect(report["rightAfterTheCall"] == "none not installed", "the removal waits for the Chinese pack: \(report)")
        #expect(report[other] == "1.1.0 installed 1.1.0", "the other pack is not updated in the same round: \(report)")
        #expect(report["\(other).afterTheNextCheck"] == "1.1.0 installed 1.1.0", "the other pack is never updated: \(report)")
    }

    @Test(arguments: packs, moments) func aClickDuringTheUpdateEndsOnceWithTheNewestVersion(pack: String, moment: String) throws {
        let report = try PackSwitchChild.run("click-\(moment)-\(pack)")
        expectTheMoment(report, moment)
        #expect(report["atTheEnd"] == "1.1.0 installed 1.1.0", "\(report)")
        #expect(report["afterTheNextChecks"] == "1.1.0 installed 1.1.0", "\(report)")
        #expect(report["done"] == "1", "the click was not answered once: \(report)")
        #expect(report["others"] == pack, "something is left of the two updates: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
    }

    @Test(arguments: packs) func aClickDuringTheDownloadTakesTheVersionThatCameOutMeanwhile(pack: String) throws {
        let report = try PackSwitchChild.run("click-after-a-newer-one-came-out-\(pack)")
        #expect(report["atTheEnd"] == "1.2.0 installed 1.2.0", "\(report)")
        #expect(report["done"] == "1", "\(report)")
    }

    @Test(arguments: packs) func aVersionForANewerAppIsNotInstalled(pack: String) throws {
        let report = try PackSwitchChild.run("for-a-newer-app-\(pack)")
        #expect(report["looksAtTheIndex"] == "true", "the test never came to the look: \(report)")
        #expect(report["first"] == "1.0.0 installed 1.0.0", "\(report)")
        #expect(report["withOneForThisApp"] == "1.1.0 installed 1.1.0", "\(report)")
        #expect(report["downloadsForTheNewerApp"] == "0", "\(report)")
    }

    @Test(arguments: packs) func theTablesOfTheNewVersionAreUsed(pack: String) throws {
        let report = try PackSwitchChild.run("tables-\(pack)")
        #expect(report["before"] == "of 1.0.0", "\(report)")
        #expect(report["whenTold"] == "of 1.1.0", "an open field that is told takes the old tables again: \(report)")
        #expect(report["after"] == "of 1.1.0", "\(report)")
    }

    private func expectTheMoment(_ report: PackSwitchChild.Report, _ moment: String) {
        let expected = switch moment {
        case "as-the-files-go-in": "1.1.0 on disk, told 0 times"
        case "as-the-fields-are-told": "1.1.0 on disk, told 1 times"
        default: "1.0.0 on disk, told 0 times"
        }
        #expect(report["moment"] == expected, "the test missed its moment: \(report)")
    }

    static let scenes = (name: "KoreanHindi", swift: #"""
    import AllInOneIMECore
    import Foundation

    @MainActor
    enum KoreanHindi {
        static let all: [String: Scene] = [LanguagePack.koreanHangul, .hindiPhonetic].reduce(into: together) { (scenes: inout [String: Scene], pack) in
            let id = pack.id
            scenes["alone-\(id)"] = { try await alone(pack) }
            scenes["typing-from-the-start-\(id)"] = { try await typing(pack, fromTheStart: true) }
            scenes["typing-from-the-download-on-\(id)"] = { try await typing(pack, fromTheStart: false) }
            scenes["updates-switched-off-\(id)"] = { try await unwanted(pack) { LiveConfig.currentIfValid?.checkForUpdates = false } }
            scenes["no-checks-in-the-background-\(id)"] = { try await unwanted(pack) { Stage.updates.checksInBackground = false } }
            scenes["not-the-installed-app-\(id)"] = { try await unwanted(pack) { UpdateLocations.runningIsInstalled = false } }
            scenes["switched-off-while-it-waits-\(id)"] = { try await switchedOffWhileItWaits(pack) }
            scenes["only-\(id)-is-installed"] = { try await onlyOneIsInstalled(pack) }
            scenes["for-a-newer-app-\(id)"] = { try await forANewerApp(pack) }
            scenes["tables-\(id)"] = { try await tables(pack) }
            scenes["remove-on-the-chinese-trial-\(id)"] = { try await removeOnTheChineseTrial(pack) }
            scenes["click-after-a-newer-one-came-out-\(id)"] = {
                try await whileItDownloads(pack) {
                    try PackShelf.offer("1.2.0", of: pack)
                    click(pack)
                }
                tell("atTheEnd", pack)
                report("done", done)
            }
            for (name, moment) in moments {
                scenes["remove-\(name)-\(id)"] = { try await removed(pack, at: moment) }
                scenes["click-\(name)-\(id)"] = { try await clicked(pack, at: moment) }
            }
        }

        private typealias Moment = @MainActor (LanguagePack, @escaping @MainActor () throws -> Void) async throws -> Void
        private static let together: [String: Scene] = [
            "all-three": { try await allThree() }, "all-three-and-the-chinese-one-does-not-type": { try await allThree(types: false) },
            "no-pack-at-all": noPackAtAll,
        ]
        private static let moments: [String: Moment] = [
            "while-it-waits": whileItWaits, "while-it-downloads": whileItDownloads, "as-the-files-go-in": asTheFilesGoIn,
            "as-the-fields-are-told": asTheFieldsAreTold,
        ]
        private static var done = 0
        private static let told = Told { "\(LanguagePack.catalog.map(Stage.version(of:)))" }

        private static func about(_ pack: LanguagePack) -> String { "\(Stage.version(of: pack)) \(Stage.state(of: pack))" }
        private static func tell(_ key: String, _ pack: LanguagePack) { report(key, about(pack)) }

        private static func tellTheMoment(_ pack: LanguagePack) {
            report("moment", "\(Stage.version(of: pack)) on disk, told \(told.count) times")
        }

        private static func tellAll() {
            for pack in LanguagePack.catalog { tell(pack.id, pack) }
            report("loads", Stage.rime.loads.map(\.version).joined(separator: " "))
            report("trials", Stage.rime.trials.joined(separator: " "))
            report("transfers", Stage.packs.isTransferring)
        }

        private static var folders: String {
            ((try? FileManager.default.contentsOfDirectory(atPath: Places.packs.path)) ?? []).sorted().joined(separator: " ")
        }

        private static func start(_ pack: LanguagePack) throws {
            _ = told
            try PackShelf.install("1.0.0", of: pack)
            try PackShelf.offer(Stage.new, of: pack)
            Stage.packs.launch()
        }

        private static func theUpdateAfterTheStart() async throws {
            User.isAway()
            try await Stage.pass(40)
            try await Stage.theEnd()
        }

        private static func theNextCheck() async throws {
            User.isAway()
            Stage.packs.updateSilently()
            try await Stage.theEnd()
        }

        private static func alone(_ pack: LanguagePack) async throws {
            let told = Told { about(pack) }
            try start(pack)
            User.isAway()
            try await Stage.pass(28, by: 1)
            report("requestsBeforeThirtySeconds", ShelfProtocol.requests)
            try await theUpdateAfterTheStart()
            report("versionAfterTheStart", Stage.version(of: pack))
            report("stateAfterTheStart", Stage.state(of: pack))
            report("toldAfterTheStart", told.takeAll())
            for next in ["1.2.0", "1.3.0"] {
                try PackShelf.offer(next, of: pack)
                try await theNextCheck()
                report("versionAfterTheCheckFor\(next)", Stage.version(of: pack))
                report("stateAfterTheCheckFor\(next)", Stage.state(of: pack))
                report("toldAfterTheCheckFor\(next)", told.takeAll())
            }
            report("loads", Stage.rime.loads.count)
            report("trials", Stage.rime.trials.count)
            report("chinese", Stage.version)
            report("others", folders)
            report("transfers", Stage.packs.isTransferring)
        }

        private static func startAllThree(types: Bool = true) throws {
            for pack in [LanguagePack.koreanHangul, .hindiPhonetic] {
                try PackShelf.install("1.0.0", of: pack)
                try PackShelf.offer(Stage.new, of: pack)
            }
            try Stage.start(types: types)
        }

        private static func allThree(types: Bool = true) async throws {
            try startAllThree(types: types)
            try await theUpdateAfterTheStart()
            tellAll()
        }

        private static func typing(_ pack: LanguagePack, fromTheStart: Bool) async throws {
            let told = Told { about(pack) }
            let files = Stage.files(in: LanguagePackStore().folder(pack))
            try start(pack)
            let installed = Stage.files(in: LanguagePackStore().folder(pack))
            guard files != installed else { throw Missed("the folder of \(pack.id) is not looked at") }
            var changedAt: TimeInterval?
            func look() {
                if changedAt == nil, Stage.files(in: LanguagePackStore().folder(pack)) != installed { changedAt = Stage.now }
            }
            let archive = PackShelf.archive(Stage.new, of: pack)
            if fromTheStart {
                User.types()
                try await Stage.pass(30) { look() }
                try await Stage.until("the update asks whether anybody types") { Stage.updates.asks > 0 }
            } else {
                User.isAway()
                ShelfProtocol.hold(archive)
                try await Stage.pass(30)
                try await Stage.until("the download begins") { ShelfProtocol.waits(for: archive) }
                User.types()
                let asked = Stage.updates.asks
                ShelfProtocol.release(archive)
                try await Stage.until("the update asks again before the switch") { Stage.updates.asks > asked || Stage.version(of: pack) != "1.0.0" }
            }
            try await Stage.calm()
            for _ in 0..<90 {
                User.types()
                try await Stage.pass(10) { look() }
            }
            tell("whileTyping", pack)
            let lastKey = Stage.updates.lastKey
            try await Stage.pass(lastKey + 595 - Stage.now, by: 5) { look() }
            tell("beforeTenQuietMinutes", pack)
            report("toldBeforeTenQuietMinutes", told.takeAll())
            try await Stage.pass(until: "the new version is in", by: 5) {
                look()
                return Stage.state(of: pack) == "installed 1.1.0"
            }
            look()
            report("changedAfterTheLastKey", (changedAt ?? .infinity) - lastKey)
            try await Stage.theEnd()
            tell("atTheEnd", pack)
        }

        private static func unwanted(_ pack: LanguagePack, _ because: () -> Void) async throws {
            because()
            let told = Told { about(pack) }
            try start(pack)
            let installed = Stage.files(in: LanguagePackStore().folder(pack))
            try await theUpdateAfterTheStart()
            for _ in 0..<2 { try await theNextCheck() }
            report("requests", ShelfProtocol.requests)
            report("changed", Stage.files(in: LanguagePackStore().folder(pack)) != installed)
            report("told", told.takeAll())
            report("transfers", Stage.packs.isTransferring)
        }

        private static func switchedOffWhileItWaits(_ pack: LanguagePack) async throws {
            var (requests, installed) = (0, [String]())
            try await whileItWaits(pack) {
                (requests, installed) = (ShelfProtocol.requests, Stage.files(in: LanguagePackStore().folder(pack)))
                LiveConfig.currentIfValid?.checkForUpdates = false
            }
            User.isAway()
            try await Stage.pass(1200)
            try await Stage.theEnd()
            report("requestsAfterwards", ShelfProtocol.requests - requests)
            report("changed", Stage.files(in: LanguagePackStore().folder(pack)) != installed)
            report("transfers", Stage.packs.isTransferring)
        }

        private static func onlyOneIsInstalled(_ pack: LanguagePack) async throws {
            for other in LanguagePack.catalog where other != pack { try PackShelf.offer(Stage.new, of: other) }
            try start(pack)
            try await theUpdateAfterTheStart()
            for _ in 0..<2 { try await theNextCheck() }
            tellAll()
            for one in LanguagePack.catalog { report("\(one.id).downloads", ShelfProtocol.asked(PackShelf.archive(Stage.new, of: one))) }
        }

        private static func noPackAtAll() async throws {
            for pack in LanguagePack.catalog { try PackShelf.offer(Stage.new, of: pack) }
            Stage.packs.launch()
            try await theUpdateAfterTheStart()
            for _ in 0..<2 { try await theNextCheck() }
            report("requests", ShelfProtocol.requests)
            report("others", folders)
            report("transfers", Stage.packs.isTransferring)
        }

        private static func forANewerApp(_ pack: LanguagePack) async throws {
            try PackShelf.install("1.0.0", of: pack)
            try PackShelf.offer("1.2.0", of: pack, minAppVersion: "99.0.0")
            Stage.packs.launch()
            try await theUpdateAfterTheStart()
            report("looksAtTheIndex", ShelfProtocol.asked(PackShelf.index) > 0)
            tell("first", pack)
            try PackShelf.offer(Stage.new, of: pack)
            try await theNextCheck()
            tell("withOneForThisApp", pack)
            report("downloadsForTheNewerApp", ShelfProtocol.asked(PackShelf.archive("1.2.0", of: pack)))
        }

        private static func tables(_ pack: LanguagePack) async throws {
            try PackShelf.install("1.0.0", of: pack) { try marked($0, "of 1.0.0", pack) }
            try PackShelf.offer(Stage.new, of: pack) { try marked($0, "of 1.1.0", pack) }
            report("before", mark(pack))
            let told = Told { mark(pack) }
            Stage.packs.launch()
            try await theUpdateAfterTheStart()
            report("whenTold", told.takeAll())
            report("after", mark(pack))
        }

        private static func marked(_ table: Data, _ mark: String, _ pack: LanguagePack) throws -> Data {
            guard var kept = try JSONSerialization.jsonObject(with: table) as? [String: Any] else { throw Missed("the table of \(pack.id)") }
            let part = pack == .koreanHangul ? "keys" : "words"
            guard var entries = kept[part] as? [String: String] else { throw Missed("\(part) of \(pack.id)") }
            entries["the mark of this test"] = mark
            kept[part] = entries
            return try JSONSerialization.data(withJSONObject: kept)
        }

        private static func mark(_ pack: LanguagePack) -> String {
            let entries = pack == .koreanHangul ? Stage.packs.hangulTables()?.keys : Stage.packs.hindiTables()?.words
            return entries?["the mark of this test"] ?? "none"
        }

        private static func click(_ pack: LanguagePack) { Stage.packs.download(pack) { done += 1 } }

        private static func whileItWaits(_ pack: LanguagePack, _ act: @escaping @MainActor () throws -> Void) async throws {
            try start(pack)
            User.types()
            try await Stage.pass(30)
            try await Stage.until("the update asks whether anybody types") { Stage.updates.asks > 0 }
            try await Stage.calm()
            tellTheMoment(pack)
            try act()
            try await Stage.theEnd()
        }

        private static func whileItDownloads(_ pack: LanguagePack, _ act: @escaping @MainActor () throws -> Void) async throws {
            let archive = PackShelf.archive(Stage.new, of: pack)
            try start(pack)
            User.isAway()
            ShelfProtocol.hold(archive)
            try await Stage.pass(30)
            try await Stage.until("the download begins") { ShelfProtocol.waits(for: archive) }
            tellTheMoment(pack)
            try act()
            try await Stage.until("the silent download is over") { !ShelfProtocol.waits(for: archive) || ShelfProtocol.asked(archive) > 1 }
            ShelfProtocol.release(archive)
            try await Stage.theEnd()
        }

        private static func asTheFilesGoIn(_ pack: LanguagePack, _ act: @escaping @MainActor () throws -> Void) async throws {
            var acted: Result<Void, Error>?
            Stage.updates.onAsk = {
                guard ShelfProtocol.asked(PackShelf.archive(Stage.new, of: pack)) > 0 else { return }
                Stage.updates.onAsk = {}
                Task { @MainActor in
                    holdTheMainThread { Stage.version(of: pack) == Stage.new }
                    tellTheMoment(pack)
                    acted = Result { try act() }
                }
            }
            try start(pack)
            User.isAway()
            try await Stage.pass(30)
            try await Stage.until("the new files are in the folder") { acted != nil }
            try acted?.get()
            try await Stage.theEnd()
        }

        private static func holdTheMainThread(until done: () -> Bool) {
            let end = ContinuousClock.now + .seconds(20)
            while !done(), ContinuousClock.now < end { Thread.sleep(forTimeInterval: 0.001) }
        }

        private static func asTheFieldsAreTold(_ pack: LanguagePack, _ act: @escaping @MainActor () throws -> Void) async throws {
            var acted: Result<Void, Error>?
            told.onFirst = {
                tellTheMoment(pack)
                acted = Result { try act() }
            }
            try start(pack)
            User.isAway()
            try await Stage.pass(30)
            try await Stage.until("open fields are told") { acted != nil }
            try acted?.get()
            try await Stage.theEnd()
        }

        private static func removed(_ pack: LanguagePack, at moment: Moment) async throws {
            try await moment(pack) {
                Stage.packs.remove(pack)
                report("rightAfterTheCall", Stage.state(of: pack))
            }
            tell("atTheEnd", pack)
            try await theChecksAfterwards(pack)
            report("tables", mark(pack) != "none" || Stage.packs.hangulTables() != nil || Stage.packs.hindiTables() != nil)
        }

        private static func clicked(_ pack: LanguagePack, at moment: Moment) async throws {
            try await moment(pack) { click(pack) }
            tell("atTheEnd", pack)
            try await theChecksAfterwards(pack)
            report("done", done)
        }

        private static func theChecksAfterwards(_ pack: LanguagePack) async throws {
            let requests = ShelfProtocol.requests
            User.isAway()
            try await Stage.pass(1200, by: 60)
            for _ in 0..<2 { try await theNextCheck() }
            tell("afterTheNextChecks", pack)
            report("requestsAfterwards", ShelfProtocol.requests - requests)
            report("others", folders)
            report("transfers", Stage.packs.isTransferring)
        }

        private static func removeOnTheChineseTrial(_ pack: LanguagePack) async throws {
            Stage.rime.readyAfter[Stage.new] = 60
            try startAllThree()
            User.isAway()
            try await Stage.pass(30)
            try await Stage.until("the new Chinese pack is on trial") { Stage.rime.loaded == Stage.new }
            try await Stage.calm()
            Stage.packs.remove(pack)
            tell("rightAfterTheCall", pack)
            try await Stage.theEnd()
            tellAll()
            try await theNextCheck()
            for one in LanguagePack.catalog { tell("\(one.id).afterTheNextCheck", one) }
        }
    }

    @MainActor
    final class Told {
        private var seen: [String] = []
        private var observer: NSObjectProtocol?
        var count: Int { seen.count }
        var onFirst: (@MainActor () -> Void)?

        init(_ look: @escaping @MainActor () -> String) {
            observer = NotificationCenter.default.addObserver(forName: .allInOneIMEConfigChanged, object: nil, queue: nil) { _ in
                MainActor.assumeIsolated { self.hear(look()) }
            }
        }

        private func hear(_ what: String) {
            seen.append(what)
            Trace.add("open fields are told: \(what)")
            let first = onFirst
            onFirst = nil
            first?()
        }

        func takeAll() -> String {
            defer { seen = [] }
            return seen.joined(separator: ", ")
        }
    }
    """#)
}
