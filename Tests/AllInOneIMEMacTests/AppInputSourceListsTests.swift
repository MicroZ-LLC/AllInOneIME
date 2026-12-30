import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.enabled(if: ExtensionSourceCommandLine.binary != nil, "needs the built app binary (swift build)"))
struct AppInputSourceListsTests {
    static let ours = "com.allinoneime.inputmethod.AllInOneIME"

    private func caches(_ files: [String: String], check: (URL) throws -> Void) throws {
        let folder = TestScratch.temporary("app-lists-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for (path, text) in files {
            let file = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data([0, 1] + Array(text.utf8) + [0, 0xFF]).write(to: file)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try #require(ExtensionSourceCommandLine.binary))
        process.arguments = ["--remove-stale-lists", folder.path]
        process.environment = ProcessInfo.processInfo.environment.filter { $0.key != "DYLD_LIBRARY_PATH" }
        (process.standardInput, process.standardOutput, process.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice, FileHandle.nullDevice)
        try process.run()
        process.waitUntilExit()
        try check(folder)
    }

    private func left(of paths: some Sequence<String>, in folder: URL) -> Set<String> {
        Set(paths.filter { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) })
    }

    @Test func aListAnAppKeptFromBeforeTheInstallIsRemoved() throws {
        let files = ["com.tencent.xinWeChat/com.apple.IntlDataCache.le": "names",
                     "com.tencent.xinWeChat/com.apple.IntlDataCache.le.kbdx": "com.apple.keylayout.US",
                     "com.tencent.xinWeChat/other.db": "chats"]
        try caches(files) { folder in
            #expect(left(of: files.keys, in: folder) == ["com.tencent.xinWeChat/other.db"])
        }
    }

    @Test func aListThatHasUsAndTheSystemsOwnAreLeftAlone() throws {
        let files = ["com.apple.IntlDataCache.le.kbdx": "com.apple.keylayout.US",
                     "com.tencent.xinWeChat/com.apple.IntlDataCache.le": "names",
                     "com.tencent.xinWeChat/com.apple.IntlDataCache.le.kbdx": "com.apple.keylayout.US " + Self.ours]
        try caches(files) { folder in
            #expect(left(of: files.keys, in: folder) == Set(files.keys))
        }
    }
}
