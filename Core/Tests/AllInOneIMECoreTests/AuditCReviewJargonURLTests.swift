import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The review of 0.7.8's freeze audit, part C: the jargon list's URL (`Config.jargonURL`) is asked for on the typing path
/// (the jargon loaded as keys come: `LiveJargon`). `URL(fileURLWithPath:)` without `isDirectory:` asks the file system
/// whether the path is a folder, each time: a file-system call on the main thread with every key, on a network volume
/// too. The URL is made from the setting alone. Seen from outside: a path that names a folder that is there still makes
/// a URL without a folder's trailing slash (a lookup would add it).
struct AuditCReviewJargonURLTests {
    @Test func theJargonURLIsMadeWithoutAskingTheFileSystem() throws {
        let folder = TestScratch.temporary("auditc-review-jargon-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var config = Config.default
        config.jargonFile = folder.path
        let url = config.jargonURL
        #expect(!url.hasDirectoryPath, "\(url.absoluteString): made after asking the file system whether \(folder.path) is a folder")
        #expect(url.standardizedFileURL.path == folder.standardizedFileURL.path, "\(url.path)")
    }
}
