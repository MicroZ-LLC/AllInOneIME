import AllInOneIMECore
import Foundation
import Testing

@Suite("The published Chinese pack: what make takes and when", .removesItsScratch)
struct PublishedPackDepsAcceptanceTests {
    typealias Rig = PublishedPackRig

    static let releases = "https://github.com/MicroZ-LLC/AllInOneIME-languages/releases/download"
    static let ofThePack = ["zh-pinyin", "AllInOneIME-languages", "rime-data", "rime-ice", "rime_ice", "pack.json", "rime-quick", "rime-cangjie",
                            "quick5", "cangjie5"]

    private static func commands(_ target: String, thirdParty: URL, rig: Rig) throws -> [String] {
        let build = rig.folder.appendingPathComponent("build").path
        let run = try BundleAuditRig.run(URL(fileURLWithPath: "/usr/bin/make"), ["-n", "-C", BundleAuditRig.root.path, target,
                                                                                "ALLINONEIME_THIRDPARTY=\(thirdParty.path)", "BUILD_DIR=\(build)"])
        try #require(run.status == 0, "make -n \(target): \(run.output.suffix(1500))")
        return run.output.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
    }

    private static func errors(_ run: BundleAuditRig.Run) -> String {
        run.output.components(separatedBy: "\n").drop { !$0.hasPrefix("error: ") }.joined(separator: "\n")
    }

    private static func expectUsable(_ rig: Rig, _ old: Rig.Pack, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let before = try rig.inUse(), unpacked = rig.log("tar"), fetched = rig.log("curl")
        try rig.pin(old)
        let run = try rig.make("deps", sourceLocation: sourceLocation)
        #expect(run.status == 0, "with pack \(old.version) pinned again: \(run.output.suffix(1500))", sourceLocation: sourceLocation)
        let nothingNew = rig.log("tar") == unpacked && rig.log("curl") == fetched
        #expect(nothingNew, "rime-data no longer counts as pack \(old.version)", sourceLocation: sourceLocation)
        try rig.expectAsBefore(before, "with pack \(old.version) pinned again", sourceLocation: sourceLocation)
    }

    @Test(arguments: ["build", "app", "install"])
    func aBuildNamesNoPack(target: String) throws {
        let rig = try Rig()
        let empty = rig.folder.appendingPathComponent("nothing-yet", isDirectory: true)
        for (folder, hasTheAppsOwn) in [(empty, false), (rig.thirdParty, true)] {
            let commands = try Self.commands(target, thirdParty: folder, rig: rig)
            let named = commands.filter { line in Self.ofThePack.contains { line.contains($0) } }
            #expect(named.isEmpty, "make \(target) needs the Chinese pack or rime-ice: \(named.prefix(6))")
            let fetches = commands.filter { $0.contains("curl ") }
            #expect(fetches.isEmpty == hasTheAppsOwn, "make \(target) downloads what the app ships, and only when it isn't there: \(fetches)")
        }
    }

    @Test func depsNamesThePinnedPack() throws {
        let rig = try Rig(), version = try PackPin.value("PACK_VERSION"), sha256 = try PackPin.value("PACK_SHA256")
        let archive = "zh-pinyin-\(version).tar.xz"
        for folder in [rig.folder.appendingPathComponent("nothing-yet", isDirectory: true), rig.thirdParty] {
            let commands = try Self.commands("deps", thirdParty: folder, rig: rig)
            let fetches = commands.filter { $0.contains("curl ") && "\($0) ".contains(" \(Self.releases)/zh-pinyin-\(version)/\(archive) ") }
            #expect(fetches.count == 1, "make deps downloads the pack the Makefile pins: \(commands.filter { $0.contains("zh-pinyin") })")
            let checks = commands.filter { $0.contains("shasum -a 256 -c") && $0.contains(sha256) && $0.contains("/\(archive)") }
            #expect(checks.count == 1, "make deps checks it against PACK_SHA256")
            let rimeIce = commands.filter { $0.contains("iDvel") || $0.contains("full.zip") }
            #expect(rimeIce.isEmpty, "rime-ice comes in the pack, not from its own release: \(rimeIce)")
        }
    }

    @Test func theFirstTimeItIsDownloadedAndUnpacked() throws {
        let rig = try Rig(), pack = try rig.pack("1.2.0")
        try rig.install(pack)
        let fetched = rig.log("curl")
        let address = "\(Self.releases)/zh-pinyin-1.2.0/zh-pinyin-1.2.0.tar.xz"
        #expect(fetched.count == 1 && fetched.first?.hasSuffix(" \(address)") == true, "one download, of the version pinned: \(fetched)")
        try rig.expectInPlace(pack)
    }

    @Test func anArchiveThatIsNotThePinnedOneIsRefused() throws {
        let rig = try Rig(), old = try rig.pack("1.1.0"), published = try rig.pack("1.2.0")
        let publishedBytes = try Data(contentsOf: published.archive)
        let other = try rig.pack("1.2.0")
        try #require(other.sha256 != published.sha256)
        try rig.install(old)
        try rig.pin(published)
        let before = try rig.inUse(), unpacked = rig.log("tar")
        let run = try rig.make("deps"), errors = Self.errors(run)
        let archive = rig.thirdParty.appendingPathComponent("zh-pinyin-1.2.0.tar.xz")
        #expect(run.status != 0, "make deps takes a pack with another SHA-256")
        #expect(errors.contains("PACK_SHA256") && errors.contains(archive.path), "its error names PACK_SHA256 and the file: \(run.output.suffix(1500))")
        #expect(rig.log("tar") == unpacked, "an archive that isn't the pinned one is unpacked: \(rig.log("tar"))")
        try rig.expectAsBefore(before, "after a pack with another SHA-256")
        try Self.expectUsable(rig, old)

        try publishedBytes.write(to: published.archive)
        try FileManager.default.removeItem(at: archive)
        try rig.install(published)
        try rig.expectInPlace(published)
    }

    @Test func aDownloadThatStopsIsNotTakenForThePack() throws {
        let rig = try Rig(), old = try rig.pack("1.1.0"), new = try rig.pack("1.2.0")
        try rig.install(old)
        try rig.pin(new)
        try rig.stop("curl", .fails)
        let before = try rig.inUse()
        let run = try rig.make("deps")
        #expect(run.status != 0, "make deps goes on after a download that stopped")
        let left = FileManager.default.fileExists(atPath: rig.thirdParty.appendingPathComponent("zh-pinyin-1.2.0.tar.xz").path)
        #expect(!left, "half a download has the archive's name")
        try rig.expectAsBefore(before, "after a download that stopped")
        try rig.goOn("curl")
        try rig.install(new)
        try rig.expectInPlace(new)
    }

    @Test(arguments: Rig.Stop.allCases)
    func anUnpackingThatStopsKeepsTheOldData(how: Rig.Stop) throws {
        let rig = try Rig(), old = try rig.pack("1.1.0"), new = try rig.pack("1.2.0")
        try rig.install(old)
        try rig.pin(new)
        try rig.stop("tar", how)
        let before = try rig.inUse(), unpacked = rig.log("tar").count
        let run = try rig.make("deps")
        #expect(run.status != 0 && rig.log("tar").count == unpacked + 1, "\(how): the unpacking stopped and make deps with it: \(run.output.suffix(800))")
        try rig.expectAsBefore(before, "after an unpacking that stopped (\(how))")
        try rig.goOn("tar")
        try Self.expectUsable(rig, old)
        try rig.install(new)
        try rig.expectInPlace(new)
    }

    @Test func aFirstUnpackingThatStopsLeavesNoPack() throws {
        let rig = try Rig(), pack = try rig.pack("1.2.0")
        try rig.pin(pack)
        try rig.stop("tar", .runKilled)
        let run = try rig.make("deps")
        let left = try Rig.files(in: rig.data)
        #expect(run.status != 0 && left.isEmpty, "half a pack is in rime-data: \(left.keys.sorted().prefix(8))")
        try rig.goOn("tar")
        try rig.install(pack)
        try rig.expectInPlace(pack)
    }

    @Test func anArchiveThatHoldsAnotherVersionIsRefused() throws {
        let rig = try Rig(), old = try rig.pack("1.1.0"), wrong = try rig.pack("1.2.0", holding: "1.1.9")
        try rig.install(old)
        try rig.pin(wrong)
        let before = try rig.inUse()
        let run = try rig.make("deps"), errors = Self.errors(run)
        #expect(run.status != 0, "make deps takes a pack whose pack.json says 1.1.9 for 1.2.0")
        #expect(errors.contains("1.1.9") && errors.contains("PACK_VERSION"), "its error names the version found and PACK_VERSION: \(run.output.suffix(1500))")
        try rig.expectAsBefore(before, "after a pack that holds another version")
        try Self.expectUsable(rig, old)
    }

    @Test func aPackFromAnotherRimeIceIsRefusedUntilTheAuditsListIsRenewed() throws {
        let rig = try Rig(), release = "2099.01.01"
        let old = try rig.pack("1.1.0"), new = try rig.pack("1.2.0", madeFrom: "rime-ice \(release)")
        try rig.install(old)
        try rig.pin(new)
        let before = try rig.inUse()
        let run = try rig.make("deps"), errors = Self.errors(run)
        #expect(run.status != 0, "make deps takes a pack whose rime-ice files the licence audit doesn't know")
        for word in [Rig.listScript, Rig.list, release, rig.listed] {
            #expect(errors.contains(word), "its error names \(word): \(run.output.suffix(1500))")
        }
        try rig.expectAsBefore(before, "after a pack from another rime-ice")
        try Self.expectUsable(rig, old)

        try rig.listRimeIce(release)
        try rig.install(new)
        try rig.expectInPlace(new)
    }

    @Test func aRenewedListNeedsAPackOfItsRelease() throws {
        let rig = try Rig(), old = try rig.pack("1.1.0"), release = "2099.01.01"
        try rig.install(old)
        try rig.listRimeIce(release)
        let before = try rig.inUse()
        let run = try rig.make("deps"), errors = Self.errors(run)
        #expect(run.status != 0, "rime-data is made from rime-ice \(rig.listed), the audit's list from \(release)")
        #expect(errors.contains(Rig.listScript) && errors.contains(release), "its error names the script to run: \(run.output.suffix(1500))")
        try rig.expectAsBefore(before, "after a list of another rime-ice")
        let new = try rig.pack("1.1.1", madeFrom: "rime-ice \(release)")
        try rig.install(new)
        try rig.expectInPlace(new)
    }

    @Test func aSwapThatFailsPutsTheOldDataBack() throws {
        let rig = try Rig(), old = try rig.pack("1.1.0"), new = try rig.pack("1.2.0")
        try rig.install(old)
        try rig.pin(new)
        try rig.stop("mv", .fails)
        let before = try rig.inUse()
        let run = try rig.make("deps")
        #expect(run.status != 0, "make deps says nothing of a swap that failed")
        try rig.expectAsBefore(before, "after a swap that failed")
        try Self.expectUsable(rig, old)
        try rig.install(new)
        try rig.expectInPlace(new)
    }

    @Test func aRunKilledInTheSwapIsMadeGoodByTheNext() throws {
        let rig = try Rig(), old = try rig.pack("1.1.0"), new = try rig.pack("1.2.0")
        try rig.install(old)
        try rig.pin(new)
        try rig.stop("mv", .runKilled)
        let run = try rig.make("deps")
        #expect(run.status != 0, "make deps ends well though its swap was killed")
        try rig.install(new)
        try rig.expectInPlace(new)
    }

    @Test func thePackInPlaceIsNotUnpackedAgain() throws {
        let rig = try Rig(), pack = try rig.pack("1.1.0")
        try rig.install(pack)
        for archive in [pack.archive, rig.thirdParty.appendingPathComponent(pack.archive.lastPathComponent)] {
            try FileManager.default.removeItem(at: archive)
        }
        let before = try rig.inUse(), unpacked = rig.log("tar"), fetched = rig.log("curl")
        let second = rig.folder.appendingPathComponent("second-checkout", isDirectory: true)
        try rig.addCheckout(second)
        try rig.pin(pack, in: second)
        for checkout in [rig.checkout, second] {
            try Self.date(checkout, Date())
            let run = try rig.make("deps", in: checkout)
            #expect(run.status == 0, "make deps in \(checkout.lastPathComponent) with newer files than rime-data's: \(run.output.suffix(1500))")
        }
        #expect(rig.log("tar") == unpacked && rig.log("curl") == fetched, "the pack in place is unpacked again")
        try rig.expectAsBefore(before, "with the right pack in place")
    }

    @Test func anotherVersionIsUnpackedAgainWhateverTheFilesTimes() throws {
        let rig = try Rig(), old = try rig.pack("1.1.0"), new = try rig.pack("1.2.0")
        try rig.install(old)
        for pack in [new, old] {
            try rig.pin(pack)
            try Self.date(rig.checkout, Date(timeIntervalSince1970: 1_700_000_000))
            let started = Date()
            let run = try rig.make("deps")
            try #require(run.status == 0, "make deps from another version to \(pack.version): \(run.output.suffix(1500))")
            try rig.expectInPlace(pack)
            let found = try Rig.files(in: rig.data)
            let retimed = pack.times.filter { $0.key != "pack.json" && found[$0.key]?.modified != $0.value }.keys.sorted()
            #expect(retimed.isEmpty, "librime compares the files' times with those in the prebuilt tables; changed: \(retimed)")
            let manifest = try #require(found["pack.json"]).modified
            #expect(manifest > started.addingTimeInterval(-2), "pack.json is newer than the folders made from the old pack: \(manifest)")
            try rig.letAnHourPass()
        }
    }

    @Test func dataThisRepositoryBuiltIsReplaced() throws {
        let rig = try Rig(), pack = try rig.pack("1.1.0")
        for path in Rig.packFiles + ["only-in-an-old-build.yaml"] {
            try BundleAuditRig.write("built here: \(path)\n", to: rig.data.appendingPathComponent(path))
        }
        for path in Rig.quickFiles.map({ "rime-quick/\($0)" }) + ["rime-aux-code/\(ShapeCode.cangjie.tablePath)"] {
            try BundleAuditRig.write("built here: \(path)\n", to: rig.thirdParty.appendingPathComponent(path))
        }
        try rig.letAnHourPass()
        try rig.install(pack)
        try rig.expectInPlace(pack)
    }

    @Test func quicksFolderAndTheCangjieTableFollowThePack() throws {
        let rig = try Rig(), old = try rig.pack("1.1.0"), new = try rig.pack("1.2.0")
        try rig.install(old)
        try rig.expectMadeFrom(old)
        try rig.pin(new)
        let onlyThePack = try rig.make(rig.data.appendingPathComponent("pack.json").path)
        try #require(onlyThePack.status == 0, "\(onlyThePack.output.suffix(1500))")
        try rig.install(new)
        try rig.expectInPlace(new)

        let unpacked = rig.log("tar")
        try FileManager.default.removeItem(at: rig.thirdParty.appendingPathComponent("rime-quick"))
        try FileManager.default.removeItem(at: rig.thirdParty.appendingPathComponent("rime-aux-code/\(ShapeCode.cangjie.tablePath)"))
        try rig.install(new)
        try rig.expectInPlace(new)
        #expect(rig.log("tar") == unpacked, "they are made from rime-data, without unpacking the pack again")
    }

    private static func date(_ checkout: URL, _ time: Date) throws {
        for name in try Rig.files(in: checkout).keys {
            try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: checkout.appendingPathComponent(name).path)
        }
    }
}
