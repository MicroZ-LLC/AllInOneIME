import AllInOneIMEMac
import Foundation
import Testing

/// Spec: `@open` on a document opens it, also on a volume that has no real permissions (exFAT, FAT, SMB), where every
/// file shows the execute bit (`-rwx------`). On a normal volume (APFS) an executable document (`run.txt`, mode 755)
/// is still shown in Finder, and a script (`.sh`) is shown in Finder everywhere. Uses a throwaway exFAT disk image made
/// with hdiutil (needs no network or credentials); the test records an issue and stops if it cannot be attached.
/// A pure unit test would need a seam: a filesystem-type query injected into `FileOpenPolicy.action`, e.g. a
/// `volumeHonoursExecuteBit: (URL) -> Bool` parameter, which does not exist today.
@Suite(.serialized) struct FileOpenExFATAcceptanceTests {
    private final class Volume {
        let image: URL
        let mount: URL
        init?(fileSystem: String) {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("open-vol-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            image = dir.appendingPathComponent("v.dmg")
            let name = "AIO\(UUID().uuidString.prefix(6))"
            guard Self.run(["create", "-size", "8m", "-fs", fileSystem, "-volname", name, image.path]) == 0,
                  Self.run(["attach", image.path, "-nobrowse", "-mountpoint", dir.appendingPathComponent("mnt").path]) == 0
            else { try? FileManager.default.removeItem(at: dir); return nil }
            mount = dir.appendingPathComponent("mnt")
        }
        deinit {
            _ = Self.run(["detach", mount.path, "-force"])
            try? FileManager.default.removeItem(at: image.deletingLastPathComponent())
        }
        static func run(_ args: [String]) -> Int32 {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
            p.arguments = args
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return -1 }
            p.waitUntilExit()
            return p.terminationStatus
        }
    }

    private func make(_ volume: Volume, _ name: String) throws -> URL {
        let file = volume.mount.appendingPathComponent(name)
        try Data("content\n".utf8).write(to: file)
        return file
    }

    @Test(arguments: ["report.pdf", "notes.txt", "letter.docx"])
    func documentOnExFATOpensDespiteExecuteBit(_ name: String) throws {
        guard let volume = Volume(fileSystem: "ExFAT") else {
            Issue.record("hdiutil could not create/attach an ExFAT image; test not run")
            return
        }
        let file = try make(volume, name)
        let mode = (try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber)?.intValue ?? 0
        try #require(mode & 0o111 != 0, "premise: exFAT reports an execute bit on every file")
        #expect(FileOpenPolicy.action(for: file) == .open, "a document on exFAT must open, not just be revealed")
        #expect(FileOpenPolicy.label(for: file) != "Show in Finder")
    }

    @Test func scriptOnExFATStillReveals() throws {
        guard let volume = Volume(fileSystem: "ExFAT") else {
            Issue.record("hdiutil could not create/attach an ExFAT image; test not run")
            return
        }
        let file = try make(volume, "run.sh")
        #expect(FileOpenPolicy.action(for: file) == .reveal)
    }

    @Test func executableDocumentOnNormalVolumeStillReveals() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("open-apfs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("run.txt")
        try Data("echo hi\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        #expect(FileOpenPolicy.action(for: file) == .reveal)
    }

    @Test func plainDocumentOnNormalVolumeOpens() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("open-apfs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("report.pdf")
        try Data("x".utf8).write(to: file)
        #expect(FileOpenPolicy.action(for: file) == .open)
    }
}
