import AllInOneIMETestSupport
import AllInOneIMEMac
import Foundation
import Testing

struct DiskImageAppTests {
    private func hdiutil(_ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    @Test func anAppRunFromADiskImageKeptOnTheInternalDiskIsKnownByItsFrameworks() throws {
        let folder = TestScratch.temporary("disk-image-app-\(UUID().uuidString)", isDirectory: true)
        let mount = folder.appendingPathComponent("mount", isDirectory: true)
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = folder.appendingPathComponent("App.dmg")
        try #require(try hdiutil(["create", "-size", "2m", "-fs", "HFS+", "-volname", "App", image.path]) == 0)
        try #require(try hdiutil(["attach", image.path, "-nobrowse", "-readonly", "-mountpoint", mount.path]) == 0)
        defer { _ = try? hdiutil(["detach", mount.path, "-force"]) }
        let known = ChromiumApps.Known(now: { 100 }, listFrameworks: { _ in ["Electron Framework.framework"] },
                                       locate: { _ in mount.appendingPathComponent("App.app") })
        #expect(known.isElectron("com.example.image"), "an app on a disk image was not read")
    }
}
