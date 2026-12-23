import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

struct ExternalDiskTests {
    let root: String

    init() throws {
        let made = TestScratch.temporary("ExternalDiskTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
        root = try #require(realpath(made.path, nil).map { path in
            defer { free(path) }
            return String(cString: path)
        })
        for folder in ["/Applications", "/disk"] { try FileManager.default.createDirectory(atPath: root + folder, withIntermediateDirectories: true) }
        try app("/Applications/Calculator.app")
        try app("/disk/Calendar.app")
        try FileManager.default.createSymbolicLink(atPath: root + "/Applications/Calendar.app", withDestinationPath: root + "/disk/Calendar.app")
    }

    private func app(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: root + path + "/Contents", withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleName": ((path as NSString).lastPathComponent as NSString).deletingPathExtension],
                                           format: .binary, options: 0).write(to: URL(fileURLWithPath: root + path + "/Contents/Info.plist"))
    }

    private var mounts: Mounts {
        Mounts(points: [("/", true), ("/Volumes/No Such Disk", true), (root + "/disk", true)],
               sources: ["/Volumes/No Such Disk": "/dev/disk9s1", root + "/disk": "/dev/disk10s1"],
               images: ["/dev/disk10s1": "/Volumes/No Such Disk/image.dmg"])
    }

    @Test func aLinkToAnExternalDiskIsFollowedOnPaperOnly() {
        #expect(mounts.isOnInternalDisk(root + "/Applications/Calculator.app"))
        #expect(!mounts.isOnInternalDisk(root + "/Applications/Calendar.app") && !mounts.isOnInternalDisk(root + "/disk"))
        #expect(mounts.isLocal(root + "/disk"))
    }

    @Test func theListOfTheTriggerLooksOnNoExternalDisk() {
        let volumes = ["Backup"], mounts = Mounts(points: [("/", true), ("/Volumes/Backup", true)], sources: ["/Volumes/Backup": "/dev/disk9s1"])
        #expect(!FileSearch.scopes(mounts: mounts, external: false, volumes: volumes).contains("/Volumes/Backup"))
        #expect(FileSearch.scopes(mounts: mounts, volumes: volumes).contains("/Volumes/Backup"), "@open looks there")
    }

    @Test func namesTypedAfterTheTriggerAskSpotlightForNoExternalDiskUntilOpenSearched() async {
        func scopesAsked(_ disks: ExternalDisks) async -> [[String]] {
            let (spotlight, asked) = InstantFilesTests.scripted { _ in [] }
            await withCheckedContinuation { continuation in
                Thread {
                    _ = FileSearch.search("quarterly", limit: 8, history: OpenHistory(), with: spotlight, content: false, disks: disks)
                    continuation.resume()
                }.start()
            }
            return asked.withLock { $0.map(\.scopes) }
        }
        let disks = ExternalDisks(), before = await scopesAsked(disks)
        #expect(!before.isEmpty && before.allSatisfy { $0 == FileSearch.scopes(external: false) }, "\(before)")
        disks.search()
        let after = await scopesAsked(disks)
        #expect(!after.isEmpty && after.allSatisfy { $0 == FileSearch.scopes() }, "\(after)")
    }

    @Test func appsAndOpenedFilesOfAnExternalDiskAreListedOnceOpenSearched() {
        let mounts = mounts, disks = ExternalDisks()
        let index = AppIndex(folders: [root + "/Applications"], apps: [], home: nil, disks: disks, mounts: { mounts })
        let files = InstantFiles(index: index, disks: disks, mounts: { mounts })
        FileManager.default.createFile(atPath: root + "/disk/calculations.txt", contents: nil)
        var history = OpenHistory()
        history.record(root + "/disk/calculations.txt")
        func listed(_ query: String) -> [String] {
            files.make(history: history)
            return files.results(query, history: history).map { ($0.path as NSString).lastPathComponent }
        }
        #expect(Set(listed("cal")) == ["Calculator.app"])
        disks.search()
        #expect(Set(listed("cal")) == ["Calculator.app", "Calendar.app"], "\(listed("cal"))")
        #expect(FileSearch.isThere(root + "/disk/calculations.txt", mounts: mounts)
            && !FileSearch.isThere(root + "/disk/calculations.txt", mounts: mounts, external: false))
    }
}
