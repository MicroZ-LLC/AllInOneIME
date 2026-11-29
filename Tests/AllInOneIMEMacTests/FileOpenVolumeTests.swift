@testable import AllInOneIMEMac
import Foundation
import Testing

/// `FileOpenPolicy` on a volume that keeps no permissions (exFAT, FAT, a server's share), where every file shows an
/// execute bit: the volume's answer is given (`volumeHonoursExecuteBit`), so no disk image is needed; the files are on
/// the temporary folder's own volume.
struct FileOpenVolumeTests {
    private func inScratch<T>(_ body: (URL) throws -> T) throws -> T {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("open-volume-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try body(folder)
    }

    private func file(_ name: String, in folder: URL, mode: Int) throws -> URL {
        let file = folder.appendingPathComponent(name)
        try Data("echo test\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: file.path)
        return file
    }

    @Test func theVolumesThatMakeUpTheirPermissionsAreNamed() {
        for type in ["exfat", "msdos", "smbfs", "afpfs", "webdav", "ntfs", "ExFAT"] {
            #expect(!FileOpenPolicy.honoursExecuteBit(volumeType: type), "\(type)")
        }
        for type in ["apfs", "hfs", "nfs"] { #expect(FileOpenPolicy.honoursExecuteBit(volumeType: type), "\(type)") }
        #expect(FileOpenPolicy.honoursExecuteBit(volumeType: nil), "a volume whose type can't be read keeps the bit")
    }

    @Test func theTemporaryFolderKeepsPermissions() throws {
        try inScratch { folder in
            let document = try file("notes.txt", in: folder, mode: 0o644)
            #expect(FileOpenPolicy.honoursExecuteBit(document))
        }
    }

    @Test(arguments: ["notes.txt", "report.pdf", "letter.docx"])
    func aDocumentWithTheBitOpensWhereTheBitMeansNothing(_ name: String) throws {
        try inScratch { folder in
            let document = try file(name, in: folder, mode: 0o755)
            #expect(FileOpenPolicy.action(for: document, volumeHonoursExecuteBit: { _ in false }) == .open)
            #expect(FileOpenPolicy.action(for: document, volumeHonoursExecuteBit: { _ in true }) == .reveal)
        }
    }

    /// What Launch Services runs in Terminal is still shown in Finder: a file with no extension (a Unix executable), a
    /// script by its name.
    @Test(arguments: ["install", "run.sh", "run.command"])
    func aProgramIsShownInFinderWhereTheBitMeansNothing(_ name: String) throws {
        try inScratch { folder in
            let program = try file(name, in: folder, mode: 0o755)
            #expect(FileOpenPolicy.action(for: program, volumeHonoursExecuteBit: { _ in false }) == .reveal)
        }
    }

    @Test func theVolumeIsAskedOnlyAboutAFileWithTheBit() throws {
        try inScratch { folder in
            let document = try file("notes.txt", in: folder, mode: 0o644)
            var asked = false
            #expect(FileOpenPolicy.action(for: document, volumeHonoursExecuteBit: { _ in asked = true; return true }) == .open)
            #expect(!asked)
        }
    }
}
