import Foundation
import Testing

/// Syncing the learned words (`ICloudSyncController.syncLearnedWords()`, H15/H16) looked at iCloud Drive on the main
/// thread: whether the folder is there (`engine.folder.isAvailable`), the `rime` folder made in it, and every file under it
/// asked for (`folder.downloadAll(in:)`), iCloud Drive I/O that can stall typing. Then Rime's sync started at once
/// (`syncRime`), which drops every Chinese session until it ends and, reading a file still in iCloud, waits for its
/// download: Chinese was unavailable for the whole download. The look, the folder and the download now run off the main
/// thread (the controller's serial queue), and back on the main thread Rime's sync starts only when nothing had to be
/// asked for (`== 0`); otherwise the learned words stay wanted and the next minute's timer tries again. (The core's part,
/// `downloadAll` answering 0 only when every file is local, is AuditCICloudDownloadAllTests'.) Read from the input
/// method's sources (its executable target can't be linked into a test).
struct AuditCICloudLearnedWordsTests {
    static let path = "Sources/AllInOneIME/ICloudSyncController.swift"

    /// The iCloud Drive folder is looked at, made and downloaded off the main thread.
    @Test func iCloudDriveIsReadOffTheMainThread() throws {
        let controller = try AuditCSource.code(Self.path)
        let sync = try AuditCSource.block(controller, "func syncLearnedWords(")
        #expect(!AuditCSource.positions(of: "downloadAll(", in: sync).isEmpty, "the learned words' files never asked for:\n\(sync)")
        for call in ["downloadAll(", ".isAvailable", "createDirectory("] {
            let onMain = AuditCSource.linesOnMainThread(with: call, in: sync)
            #expect(onMain.isEmpty, "iCloud Drive used on the main thread: \(onMain)")
        }
    }

    /// Rime's sync starts only when nothing had to be downloaded.
    @Test func rimeSyncsOnlyWhenNothingWasAskedFor() throws {
        let controller = try AuditCSource.code(Self.path)
        let sync = try AuditCSource.block(controller, "func syncLearnedWords(")
        // `syncRime(` in syncLearnedWords, or in a function of the file it calls.
        var places = [sync]
        let functions = try NSRegularExpression(pattern: #"func (\w+)\("#)
        for match in functions.matches(in: controller, range: NSRange(controller.startIndex..., in: controller)) {
            guard let range = Range(match.range(at: 1), in: controller) else { continue }
            let name = String(controller[range])
            guard name != "syncLearnedWords", Self.calls(name, in: sync) else { continue }
            places.append(try AuditCSource.block(controller, "func \(name)("))
        }
        #expect(places.contains { $0.contains("syncRime(") }, "Rime's sync never started:\n\(places.joined(separator: "\n"))")
        #expect(sync.contains("== 0"), "Rime's sync starts whatever was asked for from iCloud Drive:\n\(sync)")
    }

    /// Whether `code` calls a function named `name` (`name(` on its own, not the end of a longer name, nor its declaration).
    static func calls(_ name: String, in code: String) -> Bool {
        AuditCSource.positions(of: "\(name)(", in: code).contains { position in
            let before = position > code.startIndex ? code[code.index(before: position)] : " "
            return !(before.isLetter || before.isNumber || before == "_") && !code[..<position].hasSuffix("func ")
        }
    }
}
