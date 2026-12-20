import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

@Suite(.serialized)
struct Review076SecondPassMacTests {
    @Test(arguments: ["Example.APP", "Example.App", "Example.app"])
    func theInsideOfAnAppBundleIsNoCandidate(_ bundle: String) {
        #expect(!FileSearch.isCandidate("/Applications/\(bundle)/Contents/Resources/readme.txt"))
        #expect(FileSearch.isCandidate("/Applications/\(bundle)"), "the app itself is")
        #expect(FileSearch.isCandidate("/Applications/Snapp/readme.txt"), "a folder whose name only ends like one is")
    }

    private func hdiutil(_ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    @Test func anAliasToAnUnmountedVolumeMountsNothing() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("open-alias-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let name = "AliasTest\(UUID().uuidString.prefix(8))"
        let image = folder.appendingPathComponent("volume.dmg"), volume = URL(fileURLWithPath: "/Volumes/\(name)")
        guard hdiutil(["create", "-size", "2m", "-fs", "HFS+", "-volname", name, image.path]),
              hdiutil(["attach", image.path, "-nobrowse"]) else { return }
        defer { if FileManager.default.fileExists(atPath: volume.path) { _ = hdiutil(["detach", volume.path, "-force"]) } }
        let target = volume.appendingPathComponent("notes.txt")
        try Data("notes\n".utf8).write(to: target)
        let alias = folder.appendingPathComponent("notes alias")
        try URL.writeBookmarkData(target.bookmarkData(options: .suitableForBookmarkFile), to: alias)
        #expect(FileOpenPolicy.action(for: alias) == .open, "the premise: an alias to a plain file opens it")
        try #require(hdiutil(["detach", volume.path]) && !FileManager.default.fileExists(atPath: volume.path))

        #expect(FileOpenPolicy.action(for: alias) == .reveal, "its target isn't at hand: shown in Finder")
        #expect(!FileManager.default.fileExists(atPath: volume.path), "judging the row mounted the alias's volume")
    }
}
