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

    /// `name` on a server's share, named as a file without asking the disk what is there: `URL(fileURLWithPath:)` alone
    /// looks, and on a mounted share that is a request to its server, before `readsMetadata` is read.
    private static func onServer(_ name: String, in share: String = "/Volumes/share") -> URL {
        URL(fileURLWithPath: "\(share)/\(name)", isDirectory: false)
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

    @Test(arguments: ["notes.txt", "report.pdf", "letter.docx", "readme.md", "page.html", "data.json", "picture.png",
                      "archive.zip", "main.swift", "main.c", "table.csv", "photo.jpg"])
    func aDocumentWithTheBitOpensWhereTheBitMeansNothing(_ name: String) throws {
        try inScratch { folder in
            let document = try file(name, in: folder, mode: 0o755)
            #expect(FileOpenPolicy.action(for: document, volumeHonoursExecuteBit: { _ in false },
                                          openingAppID: { _ in "com.apple.TextEdit" }) == .open)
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

    /// What opening runs by its type (a shell, Perl, Python or Ruby script, a Java archive) or by the app it opens in (a
    /// Terminal session file) is shown in Finder too.
    @Test(arguments: ["run.zsh", "run.bash", "run.pl", "run.py", "run.rb", "run.jar", "session.term"])
    func aScriptOrAProgramOfAnotherKindIsShownInFinderWhereTheBitMeansNothing(_ name: String) throws {
        try inScratch { folder in
            let program = try file(name, in: folder, mode: 0o755)
            #expect(FileOpenPolicy.action(for: program, volumeHonoursExecuteBit: { _ in false }, openingAppID: { _ in nil }) == .reveal)
        }
    }

    /// A file on a server that mustn't be asked anything (`readsMetadata` false: judged by its name alone, its type and
    /// the app that opens it never looked up): what opening would run is shown in Finder, the kinds 0.7.8 added (shell,
    /// Perl, Python and Ruby scripts, Java archives) too, in either case; a document opens.
    @Test(arguments: ["zsh", "bash", "pl", "py", "rb", "jar", "command", "tool", "sh", "terminal", "term"])
    func aScriptOnAServerIsShownInFinderByItsNameAlone(_ ext: String) {
        for name in ["run.\(ext)", "RUN.\(ext.uppercased())"] {
            #expect(FileOpenPolicy.action(for: Self.onServer(name), readsMetadata: false) == .reveal, "\(name)")
        }
    }

    @Test func aDocumentOnAServerOpensByItsNameAlone() {
        for name in ["notes.txt", "report.pdf"] {
            #expect(FileOpenPolicy.action(for: Self.onServer(name), readsMetadata: false) == .open, "\(name)")
        }
    }

    /// The server's files above are named without a look at the disk: a folder at such a path still names a file.
    @Test func aFileOnAServerIsNamedWithoutLookingAtTheDisk() throws {
        try inScratch { folder in
            try FileManager.default.createDirectory(at: folder.appendingPathComponent("run.py"), withIntermediateDirectories: false)
            #expect(!Self.onServer("run.py", in: folder.path).hasDirectoryPath, "the disk was asked")
        }
    }

    /// A script of a type Launch Services doesn't know (`.fish`) is shown in Finder when the app that opens it runs it (a
    /// terminal, a launcher); with no such app it opens.
    @Test(arguments: ["net.kovidgoyal.kitty", "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty",
                      "com.apple.JavaLauncher", "org.python.PythonLauncher"])
    func whatATerminalOrALauncherOpensIsShownInFinderWhereTheBitMeansNothing(_ app: String) throws {
        try inScratch { folder in
            let script = try file("run.fish", in: folder, mode: 0o755)
            #expect(FileOpenPolicy.action(for: script, volumeHonoursExecuteBit: { _ in false }, openingAppID: { _ in app }) == .reveal)
            #expect(FileOpenPolicy.action(for: script, volumeHonoursExecuteBit: { _ in false },
                                          openingAppID: { _ in "com.apple.TextEdit" }) == .open)
            #expect(FileOpenPolicy.action(for: script, volumeHonoursExecuteBit: { _ in false }, openingAppID: { _ in nil }) == .open)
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

    /// Which app opens a file is asked only where the bit means nothing, and only of a file whose type doesn't tell.
    @Test func theOpeningAppIsAskedOnlyWhereTheBitMeansNothing() throws {
        try inScratch { folder in
            let document = try file("notes.txt", in: folder, mode: 0o755)
            var asked = false
            #expect(FileOpenPolicy.action(for: document, volumeHonoursExecuteBit: { _ in true },
                                          openingAppID: { _ in asked = true; return nil }) == .reveal)
            #expect(!asked, "the bit there is the answer")
            let script = try file("run.py", in: folder, mode: 0o755)
            #expect(FileOpenPolicy.action(for: script, volumeHonoursExecuteBit: { _ in false },
                                          openingAppID: { _ in asked = true; return nil }) == .reveal)
            #expect(!asked, "its type is the answer")
            #expect(FileOpenPolicy.action(for: document, volumeHonoursExecuteBit: { _ in false },
                                          openingAppID: { _ in asked = true; return nil }) == .open)
            #expect(asked)
        }
    }
}
