import Foundation
import Testing

struct AuditCICloudLearnedWordsTests {
    static let path = "Sources/AllInOneIME/ICloudSyncController.swift"

    @Test func iCloudDriveIsReadOffTheMainThread() throws {
        let controller = try AuditCSource.code(Self.path)
        let sync = try AuditCSource.block(controller, "func syncLearnedWords(")
        #expect(!AuditCSource.positions(of: "downloadAll(", in: sync).isEmpty, "the learned words' files never asked for:\n\(sync)")
        for call in ["downloadAll(", ".isAvailable", "createDirectory("] {
            let onMain = AuditCSource.linesOnMainThread(with: call, in: sync)
            #expect(onMain.isEmpty, "iCloud Drive used on the main thread: \(onMain)")
        }
    }

    @Test func rimeSyncsOnlyWhenNothingWasAskedFor() throws {
        let controller = try AuditCSource.code(Self.path)
        let sync = try AuditCSource.block(controller, "func syncLearnedWords(")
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

    static func calls(_ name: String, in code: String) -> Bool {
        AuditCSource.positions(of: "\(name)(", in: code).contains { position in
            let before = position > code.startIndex ? code[code.index(before: position)] : " "
            return !(before.isLetter || before.isNumber || before == "_") && !code[..<position].hasSuffix("func ")
        }
    }
}
