import Foundation
import Testing

struct PackRoomAcceptanceTests {
    @Test(arguments: ["no-room-for-important-usage-is-told", "only-room-for-important-usage-is-told", "the-disk-says-nothing"])
    func aDiskThatTellsOnlyAPartStopsNoPack(scene: String) throws {
        let report = try PackSwitchChild.run(scene)
        #expect(report["theDiskWasAsked"] == "true", "the stand-in for the disk is not the one that is asked: \(report)")
        #expect(report["byItself"] == "installed 1.1.0", "\(report)")
        #expect(report["byAClick"] == "installed 1.0.0", "\(report)")
    }

    @Test func withoutRoomNothingIsDownloadedAndAClickSaysSo() throws {
        let report = try PackSwitchChild.run("no-room")
        #expect(report["theDiskWasAsked"] == "true", "the stand-in for the disk is not the one that is asked: \(report)")
        #expect(report["byItself"] == "installed 1.0.0", "\(report)")
        #expect(report["downloads"] == "0", "\(report)")
        #expect(report["counted"] == "false", "a full disk counts as a pack that failed: \(report)")
        #expect(report["byAClick"] == "failed: \(report["theSystemsSentence"])", "\(report)")
        #expect(report["title"] == "The Chinese language pack wasn't updated", "\(report)")
        #expect(report["withRoomAgain"] == "installed 1.1.0", "\(report)")
    }

    @Test(arguments: ["zh", "en"]) func theTitleOfAFailureSaysWhetherThePackIsThere(language: String) throws {
        let report = try PackSwitchChild.run("offline-\(language)")
        let titles = language == "zh"
            ? (chinese: "中文语言包没有更新成功", korean: "韩语语言包没有下载成功")
            : (chinese: "The Chinese language pack wasn't updated", korean: "The Korean language pack didn't download")
        #expect(report["zh-pinyin.title"] == titles.chinese, "an installed pack: \(report)")
        #expect(report["ko-hangul.title"] == titles.korean, "a pack that is not installed: \(report)")
        for pack in ["zh-pinyin", "ko-hangul"] {
            #expect(report[pack].hasPrefix("failed: ") && report[pack].count > 15, "\(report)")
            #expect(!report[pack].contains("Error Domain") && !report[pack].contains("Code="), "\(report)")
        }
    }

    @Test func aRemovalThatFailsIsToldInTheSystemsWords() throws {
        let report = try PackSwitchChild.run("the-removal-fails")
        #expect(report["onDisk"] == "1.0.0", "\(report)")
        #expect(report["state"].hasPrefix("failed: ") && report["state"].count > 15, "\(report)")
        #expect(!report["state"].contains("Error Domain") && !report["state"].contains("Code="), "\(report)")
    }

    static let scenes = (name: "Room", swift: #"""
    import AllInOneIMECore
    import Foundation

    protocol PacksBeforeTheTitle {}

    extension PacksBeforeTheTitle {
        static func failedTitle(_ pack: LanguagePack, installed: Bool) -> String { "the manager has no title of its own" }
    }

    extension LanguagePackManager: PacksBeforeTheTitle {}

    @MainActor
    enum Room {
        static let all: [String: Scene] = [
            "no-room-for-important-usage-is-told": { try await installs(importantUsage: 0, anyUsage: plenty) },
            "only-room-for-important-usage-is-told": { try await installs(importantUsage: plenty, anyUsage: 0) },
            "the-disk-says-nothing": { try await installs(importantUsage: nil, anyUsage: nil) },
            "no-room": noRoom, "offline-zh": { try await offline("zh") }, "offline-en": { try await offline("en") },
            "the-removal-fails": theRemovalFails,
        ]
        private static let plenty: Int64 = 50_000_000_000

        private static func installs(importantUsage: Int64?, anyUsage: Int64?) async throws {
            Disk.says(importantUsage: importantUsage, anyUsage: anyUsage)
            try PackShelf.offer("1.0.0", of: .koreanHangul)
            try Stage.start()
            User.isAway()
            try await Stage.pass(30)
            try await Stage.theEnd()
            report("byItself", Stage.state)
            Stage.packs.download(.koreanHangul)
            try await Stage.theEnd()
            report("byAClick", Stage.state(of: .koreanHangul))
            report("theDiskWasAsked", Disk.asked > 0)
        }

        private static func noRoom() async throws {
            UIText.choice = "en"
            Disk.says(importantUsage: 5_000, anyUsage: 4_000)
            try Stage.start()
            User.isAway()
            try await Stage.pass(30)
            try await Stage.until("the index is read") { ShelfProtocol.asked(PackShelf.index) > 0 }
            try await Stage.theEnd()
            report("byItself", Stage.state)
            report("counted", Stage.keeps("autoupdate.json"))
            Stage.packs.download(Stage.pack)
            try await Stage.theEnd()
            report("byAClick", Stage.state)
            report("theSystemsSentence", CocoaError(.fileWriteOutOfSpace).localizedDescription)
            report("title", title(Stage.pack))
            report("downloads", ShelfProtocol.asked(Stage.archive))
            report("theDiskWasAsked", Disk.asked > 0)
            Disk.says(importantUsage: 0, anyUsage: plenty)
            Stage.packs.download(Stage.pack)
            try await Stage.theEnd()
            report("withRoomAgain", Stage.state)
        }

        private static func offline(_ language: String) async throws {
            UIText.choice = language
            try PackShelf.offer("1.0.0", of: .koreanHangul)
            try Stage.start()
            try await Stage.pass(10)
            ShelfProtocol.goesOffline()
            User.types()
            for pack in [Stage.pack, .koreanHangul] {
                Stage.packs.download(pack)
                try await Stage.theEnd()
                report(pack.id, Stage.state(of: pack))
                report("\(pack.id).title", title(pack))
            }
        }

        private static func theRemovalFails() async throws {
            try PackShelf.install("1.0.0", of: .koreanHangul)
            let files = FileManager.default
            try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: Places.packs.path)
            Stage.packs.remove(.koreanHangul)
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: Places.packs.path)
            report("state", Stage.state(of: .koreanHangul))
            report("onDisk", Stage.version(of: .koreanHangul))
        }

        private static func title(_ pack: LanguagePack) -> String {
            LanguagePackManager.failedTitle(pack, installed: Stage.packs.isInstalled(pack))
        }
    }

    enum Disk {
        private typealias Ask = @convention(c) (AnyObject, Selector, NSArray, UnsafeMutableRawPointer?) -> NSDictionary?
        private static let lock = NSLock()
        private static var said: [String: NSNumber] = [:]
        private static var asks = 0
        private static var standsIn = false
        private static let keys = [URLResourceKey.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey].map(\.rawValue)

        static var asked: Int { lock.withLock { asks } }

        static func says(importantUsage: Int64?, anyUsage: Int64?) {
            lock.withLock {
                said = [:]
                said[keys[0]] = importantUsage.map { NSNumber(value: $0) }
                said[keys[1]] = anyUsage.map { NSNumber(value: $0) }
            }
            if !standsIn { standIn() }
        }

        private static func standIn() {
            standsIn = true
            let ask = #selector(NSURL.resourceValues(forKeys:))
            guard let method = class_getInstanceMethod(object_getClass(Places.packs as NSURL), ask) else { return }
            let macOS = unsafeBitCast(method_getImplementation(method), to: Ask.self)
            let answer: @convention(block) (AnyObject, NSArray, UnsafeMutableRawPointer?) -> NSDictionary? = { url, wanted, error in
                let values = macOS(url, ask, wanted, error)
                guard wanted.contains(keys[0] as NSString) else { return values }
                return lock.withLock {
                    asks += 1
                    let told = NSMutableDictionary()
                    for (key, value) in values ?? [:] where !keys.contains(key as? String ?? "") { told[key] = value }
                    for (key, value) in said { told[key] = value }
                    return told
                }
            }
            method_setImplementation(method, imp_implementationWithBlock(answer))
        }
    }
    """#)
}
