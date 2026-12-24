@testable import AllInOneIMEMac
import AllInOneIMECore
import Foundation
import Testing

struct Review076OpenMacTests {
    private func inScratch<T>(_ body: (URL) throws -> T) throws -> T {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("review076-open-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        return try body(folder)
    }

    private func makeAlias(at alias: URL, to target: URL) throws {
        let bookmark = try target.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil)
        try URL.writeBookmarkData(bookmark, to: alias)
    }

    private func listed(_ name: String, in folder: URL) throws -> SearchResult {
        let rows = FileSearch.complete(folder.path + "/", limit: 50)
        return try #require(rows.first { ($0.path as NSString).lastPathComponent == name }, "\(name) isn't listed: \(rows.map(\.path))")
    }

    @Test(arguments: ["payload.command", "profile.terminal", "run-with-execute-bit"])
    func anAliasToWhatWouldRunIsShownInFinder(_ name: String) throws {
        try inScratch { folder in
            let target = folder.appendingPathComponent(name)
            try Data("echo safe test\n".utf8).write(to: target)
            if name == "run-with-execute-bit" {
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
            }
            let alias = folder.appendingPathComponent("readme")
            try makeAlias(at: alias, to: target)
            try #require(try alias.resourceValues(forKeys: [.isAliasFileKey, .isSymbolicLinkKey]).isAliasFile == true)
            try #require(try alias.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false)
            let resolved = try URL(resolvingAliasFileAt: alias)
            try #require(resolved.resolvingSymlinksInPath().path == target.resolvingSymlinksInPath().path)
            try #require(FileOpenPolicy.action(for: target) == .reveal, "the target itself is shown in Finder")

            #expect(FileOpenPolicy.action(for: alias) == .reveal, "⏎ on an alias to \(name) opens it: what it leads to runs")
            #expect(try listed("readme", in: folder).reveals, "the alias's row says it opens")
            #expect(FileSearch.result(for: alias.path).reveals, "the search's row for the alias says it opens")
        }
    }

    @Test func anAliasToADocumentOrAFolderStillOpens() throws {
        try inScratch { folder in
            let document = folder.appendingPathComponent("notes.txt")
            try Data("notes\n".utf8).write(to: document)
            let inner = folder.appendingPathComponent("Inner", isDirectory: true)
            try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
            let toDocument = folder.appendingPathComponent("notes alias")
            let toFolder = folder.appendingPathComponent("inner alias")
            try makeAlias(at: toDocument, to: document)
            try makeAlias(at: toFolder, to: inner)
            #expect(FileOpenPolicy.action(for: toDocument) == .open && FileOpenPolicy.action(for: toFolder) == .open)

            let script = folder.appendingPathComponent("payload.command")
            try Data("echo safe test\n".utf8).write(to: script)
            let link = folder.appendingPathComponent("link")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: script)
            #expect(FileOpenPolicy.action(for: link) == .reveal)
        }
    }

    @Test(arguments: ["foo.command", "tools.tool", "scripts.sh", "profiles.terminal"])
    func aFolderNamedLikeAScriptDoesWhatItsRowSays(_ name: String) throws {
        try inScratch { folder in
            let named = folder.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: named, withIntermediateDirectories: true)
            let shown = FileOpenPolicy.action(for: URL(fileURLWithPath: named.path)) == .reveal

            let row = try listed(name, in: folder)
            #expect(row.isFolder, "\(name) is listed as a folder")
            #expect(row.reveals == shown, "\(name) listed in its folder: the row says \(row.reveals ? "show in Finder" : "open"), ⏎ does \(shown ? "show in Finder" : "open")")
            let found = FileSearch.result(for: named.path)
            #expect(found.reveals == shown, "\(name) found by the search: the row says \(found.reveals ? "show in Finder" : "open"), ⏎ does \(shown ? "show in Finder" : "open")")
        }
    }

    @Test(arguments: ["Example.APP", "Example.App"])
    func anAppBundleInCapitalsIsNotAFolder(_ name: String) throws {
        try inScratch { folder in
            let app = folder.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
            #expect(try !listed(name, in: folder).isFolder, "\(name) is listed as a folder in its folder")
            #expect(!FileSearch.result(for: app.path).isFolder, "\(name) found by the search is a folder")
            #expect(FileOpenPolicy.action(for: app) == .open)
        }
    }

    @Test func anAppBundleInSmallLettersIsNotAFolderAndAFolderIsOne() throws {
        try inScratch { folder in
            let app = folder.appendingPathComponent("Example.app", isDirectory: true)
            let plain = folder.appendingPathComponent("Plain", isDirectory: true)
            try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
            #expect(try !listed("Example.app", in: folder).isFolder && !FileSearch.result(for: app.path).isFolder)
            #expect(try listed("Plain", in: folder).isFolder && FileSearch.result(for: plain.path).isFolder)
        }
    }
}
