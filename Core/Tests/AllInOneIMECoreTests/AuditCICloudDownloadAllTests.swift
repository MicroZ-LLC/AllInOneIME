import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// H16 (the core's part): the input method lets Rime's learned-words sync read the shared folder only once everything
/// under it is on this Mac, which it knows from `ICloudSyncFolder.downloadAll(in:)` asking for nothing (Rime drops every
/// Chinese session for the whole sync, and reading a file still in iCloud waits for its download). So it must say 0
/// for a folder of local files only, wherever they are under it, and more than 0 while one is a placeholder.
struct AuditCICloudDownloadAllTests {
    let root = TestScratch.temporary("auditc-icloud-\(UUID().uuidString)")
    var folder: ICloudSyncFolder { ICloudSyncFolder(url: root.appendingPathComponent("AllInOneIME")) }

    /// Local files only (in folders below it, hidden ones too): nothing asked for. One placeholder among them: asked
    /// for. No such folder at all: nothing.
    @Test func zeroAskedMeansEveryFileUnderTheFolderIsLocal() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = self.folder
        #expect(folder.downloadAll(in: "rime") == 0)
        try folder.write("rime/this-mac/rime_ice.userdb.txt", Data("# Rime user dictionary\n".utf8))
        try folder.write("rime/other-mac/rime_ice.userdb.txt", Data("# Rime user dictionary\n".utf8))
        try folder.write("rime/other-mac/installation.yaml", Data("installation_id: other-mac\n".utf8))
        try folder.write("rime/.DS_Store", Data())
        try folder.write("settings.json", Data("{}".utf8))
        #expect(folder.placeholders(in: "rime").isEmpty)
        #expect(folder.downloadAll(in: "rime") == 0)

        try folder.write("rime/third-mac/.rime_ice.userdb.txt.icloud", Data())
        #expect(folder.downloadAll(in: "rime") > 0)
        // Downloaded (the placeholder replaced by its file): nothing asked for again.
        try FileManager.default.removeItem(at: folder.url.appendingPathComponent("rime/third-mac/.rime_ice.userdb.txt.icloud"))
        try folder.write("rime/third-mac/rime_ice.userdb.txt", Data("# Rime user dictionary\n".utf8))
        #expect(folder.downloadAll(in: "rime") == 0)
    }
}
