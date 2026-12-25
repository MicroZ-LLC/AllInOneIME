import Foundation
import Testing

struct SentenceModelPackAcceptanceTests {
    @Test(arguments: [(scene: "model-goes-with-chinese", model: "1.0.0"), (scene: "damaged-model-goes-with-chinese", model: "none")])
    func removingTheChinesePackRemovesTheModelAndLeavesOtherPacks(scene: String, model: String) throws {
        let report = try PackSwitchChild.run(scene)
        #expect(report["modelBefore"] == model, "the test did not set up its model: \(report)")
        #expect(report["modelFolderBefore"] == "true", "the test did not set up its model: \(report)")
        #expect(report["chinese"] == "not installed", "\(report)")
        #expect(report["chineseOnDisk"] == "none", "\(report)")
        #expect(report["model"] == "not installed", "\(report)")
        #expect(report["modelFolder"] == "false", "the model's folder is still there: \(report)")
        #expect(report["korean"] == "installed 1.0.0", "another pack went too: \(report)")
        #expect(report["others"] == "ko-hangul", "something is left of the model, or another pack went too: \(report)")
    }

    @Test(arguments: [(scene: "model-goes-alone", link: "the model"), (scene: "damaged-model-goes-alone", link: "none")])
    func removingTheModelLeavesTheChinesePackWithoutALinkToIt(scene: String, link: String) throws {
        let report = try PackSwitchChild.run(scene)
        #expect(report["linkBefore"] == link, "\(report)")
        #expect(report["modelFolderBefore"] == "true", "the test did not set up its model: \(report)")
        #expect(report["model"] == "not installed", "\(report)")
        #expect(report["modelFolder"] == "false", "the model's folder is still there: \(report)")
        #expect(report["link"] == "none", "the Chinese pack still links to the removed model: \(report)")
        #expect(report["chinese"] == "installed 1.0.0", "\(report)")
        #expect(report["chineseOnDisk"] == "1.0.0", "\(report)")
        #expect(report["korean"] == "installed 1.0.0", "\(report)")
        #expect(report["others"] == "ko-hangul", "\(report)")
    }

    @Test(arguments: [(scene: "chinese-goes-while-the-model-downloads", wentIn: "false"),
                      (scene: "chinese-goes-while-the-model-goes-in", wentIn: "true")])
    func removingTheChinesePackEndsTheDownloadOfTheModel(scene: String, wentIn: String) throws {
        let report = try PackSwitchChild.run(scene)
        #expect(report["modelBefore"] == "downloading", "the test did not set up its download: \(report)")
        #expect(report["modelFolderBefore"] == "false", "the model was already in before the removal: \(report)")
        #expect(report["modelWentInAfterTheRemoval"] == wentIn, "the cancel did not come when the test means it to: \(report)")
        #expect(report["chinese"] == "not installed", "\(report)")
        #expect(report["chineseOnDisk"] == "none", "\(report)")
        #expect(report["model"] == "not installed", "the model came in after the Chinese pack went: \(report)")
        #expect(report["modelFolder"] == "false", "the model's folder is there without the Chinese pack: \(report)")
        #expect(report["transfers"] == "false", "\(report)")
        #expect(report["korean"] == "installed 1.0.0", "another pack went too: \(report)")
        #expect(report["others"] == "ko-hangul", "something is left of the model, or another pack went too: \(report)")
        #expect(report["doneAgain"] == "1", "the new download of the Chinese pack was not answered once: \(report)")
        #expect(report["chineseAgain"] == "installed 1.1.0", "\(report)")
        #expect(report["chineseOnDiskAgain"] == "1.1.0", "\(report)")
        #expect(report["rimeAgain"] == "1.1.0", "Rime does not run the new Chinese pack: \(report)")
        #expect(report["transfersAgain"] == "false", "\(report)")
        #expect(report["othersAgain"] == "ko-hangul", "the model came back, or another pack went: \(report)")
    }

    @Test(arguments: [(scene: "start-with-a-model", link: "the model"), (scene: "start-with-a-damaged-model", link: "none"),
                      (scene: "start-without-a-model", link: "none")])
    func theChinesePackLinksOnlyToAnIntactModelWhenRimeStarts(scene: String, link: String) throws {
        let report = try PackSwitchChild.run(scene)
        #expect(report["loads"] == "1", "Rime did not start once: \(report)")
        #expect(report["link"] == link, "\(report)")
        #expect(report["chinese"] == "installed 1.0.0", "\(report)")
    }

    @Test func theLinkFollowsTheModelEachTimeRimeStartsAgain() throws {
        let report = try PackSwitchChild.run("start-again-as-the-model-changes")
        #expect(report["loads"] == "5", "Rime did not start again each time: \(report)")
        #expect(report["linkWithoutAModel"] == "none", "\(report)")
        #expect(report["linkOnceInstalled"] == "the model", "\(report)")
        #expect(report["linkOnceDamaged"] == "none", "the Chinese pack still links to the damaged model: \(report)")
        #expect(report["linkOnceWholeAgain"] == "the model", "\(report)")
        #expect(report["linkOnceMissing"] == "none", "a link to a model that is gone is left: \(report)")
    }

    @Test func anUpdateOfTheChinesePackKeepsTheModelAndItsLink() throws {
        let report = try PackSwitchChild.run("chinese-update-with-a-model")
        #expect(report["linkBefore"] == "the model", "\(report)")
        #expect(report["chinese"] == "installed 1.1.0", "\(report)")
        #expect(report["model"] == "installed 1.0.0", "\(report)")
        #expect(report["link"] == "the model", "the new Chinese pack has no link to the model: \(report)")
    }

    @Test func theRemovalTextNamesTheModelAndItsSizeOnlyWhenItGoesToo() throws {
        let report = try PackSwitchChild.run("removal-text")
        #expect(report["chineseWithoutAModel"] == "", "\(report)")
        #expect(report["korean"] == "", "\(report)")
        #expect(report["modelItself"] == "", "\(report)")
        #expect(report["namesTheModel"] == "true", "\(report)")
        #expect(report["saysItsSize"] == "true", "\(report)")
        #expect(report["koreanWithAModel"] == "", "\(report)")
    }

    static let scenes = (name: "ModelAddOn", swift: #"""
    import AllInOneIMECore
    import Foundation

    final class HeldSwap: FileOps, @unchecked Sendable {
        private let system = Platform.current.files
        private let folder: String
        private let gate = NSCondition()
        private var (isOpen, isReached, isDone) = (false, false, false)

        init(into folder: URL) { self.folder = folder.lastPathComponent }

        var holds: Bool { gate.withLock { isReached && !isOpen } }
        var wentIn: Bool { gate.withLock { isDone } }

        func open() {
            gate.withLock {
                isOpen = true
                gate.broadcast()
            }
        }

        func swap(_ source: URL, into destination: URL, exists: Bool) throws {
            guard destination.lastPathComponent == folder else { return try system.swap(source, into: destination, exists: exists) }
            gate.withLock {
                isReached = true
                while !isOpen { gate.wait() }
            }
            try system.swap(source, into: destination, exists: exists)
            gate.withLock { isDone = true }
            Trace.add("the model is in its folder")
        }

        func recoverInterruptedSwaps(in folder: URL) { system.recoverInterruptedSwaps(in: folder) }
        func writePrivate(_ data: Data, to url: URL, stagingIn staging: URL?) throws { try system.writePrivate(data, to: url, stagingIn: staging) }
        func modificationDate(atPath path: String) -> Date? { system.modificationDate(atPath: path) }
        func trash(_ url: URL) throws { try system.trash(url) }
        func isQuarantined(_ url: URL) -> Bool { system.isQuarantined(url) }
    }

    @MainActor
    enum ModelAddOn {
        enum Model { case intact, damaged, missing }

        static let all: [String: Scene] = [
            "model-goes-with-chinese": { try await removes(.chinesePinyin, with: .intact) },
            "damaged-model-goes-with-chinese": { try await removes(.chinesePinyin, with: .damaged) },
            "model-goes-alone": { try await removes(.chineseSentences, with: .intact) },
            "damaged-model-goes-alone": { try await removes(.chineseSentences, with: .damaged) },
            "chinese-goes-while-the-model-downloads": removesChineseWhileTheModelDownloads,
            "chinese-goes-while-the-model-goes-in": removesChineseWhileTheModelGoesIn,
            "start-with-a-model": { try await starts(with: .intact) },
            "start-with-a-damaged-model": { try await starts(with: .damaged) },
            "start-without-a-model": { try await starts(with: .missing) },
            "start-again-as-the-model-changes": startsAgain,
            "chinese-update-with-a-model": updatesChinese,
            "removal-text": tellsTheRemovalText,
        ]
        private static let pack = LanguagePack.chineseSentences
        private static let content = Data("a fake sentence model".utf8)
        private static var folder: URL { LanguagePackStore().folder(pack) }
        private static var file: URL { folder.appendingPathComponent(SentenceModel.fileName) }
        private static var hasFolder: Bool { FileManager.default.fileExists(atPath: folder.path) }

        private static var link: String {
            let link = LanguagePackStore().folder(.chinesePinyin).appendingPathComponent(SentenceModel.fileName)
            guard let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: link.path) else {
                return FileManager.default.fileExists(atPath: link.path) ? "a file, not a link" : "none"
            }
            let target = URL(fileURLWithPath: destination, relativeTo: link.deletingLastPathComponent())
            let isTheModel = target.resolvingSymlinksInPath().path == file.resolvingSymlinksInPath().path
            return isTheModel ? "the model" : "a link to \(destination)"
        }

        private static func removes(_ removed: LanguagePack, with model: Model) async throws {
            try PackShelf.install("1.0.0")
            try PackShelf.install("1.0.0", of: .koreanHangul)
            try put(model)
            Stage.packs.launch()
            try await Stage.calm()
            report("modelBefore", Stage.version(of: pack))
            report("modelFolderBefore", hasFolder)
            report("linkBefore", link)
            Stage.packs.remove(removed)
            try await Stage.calm()
            try await Stage.rest()
            tell()
        }

        private static func removesChineseWhileTheModelDownloads() async throws {
            let archive = PackShelf.archive("1.0.0", of: pack)
            let swap = try startsTheModel()
            ShelfProtocol.hold(archive)
            Stage.packs.download(pack)
            try await Stage.until("the model downloads") { ShelfProtocol.waits(for: archive) }
            removesChinese()
            ShelfProtocol.release(archive)
            swap.open()
            try await tellTheEndAndDownloadChineseAgain(swap)
        }

        private static func removesChineseWhileTheModelGoesIn() async throws {
            let swap = try startsTheModel()
            Stage.packs.download(pack)
            try await Stage.until("the model is about to go in") { swap.holds }
            removesChinese()
            swap.open()
            try await tellTheEndAndDownloadChineseAgain(swap)
        }

        private static func startsTheModel() throws -> HeldSwap {
            try PackShelf.install("1.0.0")
            try PackShelf.install("1.0.0", of: .koreanHangul)
            try PackShelf.offer("1.0.0", of: pack)
            try PackShelf.offer(Stage.new)
            Stage.packs.launch()
            let swap = HeldSwap(into: folder)
            Platform.current.files = swap
            return swap
        }

        private static func removesChinese() {
            report("modelBefore", Stage.state(of: pack))
            report("modelFolderBefore", hasFolder)
            Stage.packs.remove(.chinesePinyin)
        }

        private static func tellTheEndAndDownloadChineseAgain(_ swap: HeldSwap) async throws {
            try await Stage.until("nothing is transferring any more") { !Stage.packs.isTransferring }
            try await Stage.calm()
            try await Stage.rest()
            report("modelWentInAfterTheRemoval", swap.wentIn)
            report("transfers", Stage.packs.isTransferring)
            tell()
            var done = 0
            Stage.packs.download(.chinesePinyin) { done += 1 }
            try await Stage.until("the new download of the Chinese pack is over") { !Stage.packs.isTransferring }
            try await Stage.calm()
            try await Stage.rest()
            report("doneAgain", done)
            report("chineseAgain", Stage.state)
            report("chineseOnDiskAgain", Stage.version)
            report("rimeAgain", Stage.rime.loaded)
            report("transfersAgain", Stage.packs.isTransferring)
            report("othersAgain", Stage.others)
        }

        private static func starts(with model: Model) async throws {
            try PackShelf.install("1.0.0")
            try put(model)
            Stage.packs.launch()
            try await Stage.calm()
            tell()
        }

        private static func startsAgain() async throws {
            try PackShelf.install("1.0.0")
            Stage.packs.launch()
            report("linkWithoutAModel", link)
            try put(.intact)
            RimeStartup.start()
            report("linkOnceInstalled", link)
            try damage()
            RimeStartup.start()
            report("linkOnceDamaged", link)
            try content.write(to: file)
            RimeStartup.start()
            report("linkOnceWholeAgain", link)
            try FileManager.default.removeItem(at: folder)
            RimeStartup.start()
            report("linkOnceMissing", link)
            tell()
        }

        private static func updatesChinese() async throws {
            try put(.intact)
            try Stage.start()
            report("linkBefore", link)
            User.isAway()
            try await Stage.pass(until: "the new Chinese pack is in") { Stage.state == "installed 1.1.0" && !Stage.packs.isTransferring }
            try await Stage.theEnd()
            tell()
        }

        private static func tellsTheRemovalText() async throws {
            try PackShelf.install("1.0.0")
            try PackShelf.install("1.0.0", of: .koreanHangul)
            Stage.packs.launch()
            report("chineseWithoutAModel", Stage.packs.addOnsRemoved(with: .chinesePinyin))
            report("korean", Stage.packs.addOnsRemoved(with: .koreanHangul))
            try put(.intact)
            let size = ByteCountFormatter.string(fromByteCount: LanguagePackStore().size(pack), countStyle: .file)
            try await Stage.until("the model is measured") { Stage.packs.sizeText(pack) == size }
            let text = Stage.packs.addOnsRemoved(with: .chinesePinyin)
            report("chineseWithAModel", text)
            report("namesTheModel", text.contains(pack.name.en) || text.contains(pack.name.text(chinese: true)))
            report("saysItsSize", text.contains(size))
            report("koreanWithAModel", Stage.packs.addOnsRemoved(with: .koreanHangul))
            report("modelItself", Stage.packs.addOnsRemoved(with: pack))
        }

        private static func put(_ model: Model) throws {
            guard model != .missing else { return }
            let packed = Places.shelf.appendingPathComponent("unpacked-\(pack.id)", isDirectory: true)
            try FileManager.default.createDirectory(at: packed, withIntermediateDirectories: true)
            try Data("{\"id\":\"\(pack.id)\",\"version\":\"1.0.0\"}".utf8).write(to: packed.appendingPathComponent("pack.json"))
            try content.write(to: packed.appendingPathComponent(SentenceModel.fileName))
            _ = try LanguagePackStore().adopt(pack, from: packed, version: "1.0.0")
            if model == .damaged { try damage() }
        }

        private static func damage() throws { try content.dropLast(5).write(to: file) }

        private static func tell() {
            report("chinese", Stage.state)
            report("chineseOnDisk", Stage.version)
            report("korean", Stage.state(of: .koreanHangul))
            report("model", Stage.state(of: pack))
            report("modelFolder", hasFolder)
            report("link", link)
            report("others", Stage.others)
            report("loads", Stage.rime.loads.count)
        }
    }
    """#)
}
