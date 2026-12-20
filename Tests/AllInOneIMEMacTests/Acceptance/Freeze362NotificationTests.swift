import Foundation
import Testing

struct Freeze362NotificationTests {
    static func unhoppedSites() throws -> (found: Int, unhopped: [String]) {
        let folder = AuditCSource.root.appendingPathComponent("Sources/AllInOneIME")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }.sorted()
        var found = 0
        var unhopped: [String] = []
        for name in names {
            let code = try AuditCSource.code("Sources/AllInOneIME/\(name)")
            var from = code.startIndex
            while let site = code.range(of: ".onReceive(NotificationCenter", range: from..<code.endIndex) {
                from = site.upperBound
                found += 1
                let end = code[from...].firstIndex(of: "{") ?? code.endIndex
                let publisher = code[site.lowerBound..<end]
                if !(publisher.contains(".receive(on: RunLoop.main") || publisher.contains(".receive(on: DispatchQueue.main")) {
                    let line = code[..<site.lowerBound].filter { $0 == "\n" }.count + 1
                    unhopped.append("\(name):\(line)")
                }
            }
        }
        return (found, unhopped)
    }

    @Test func everyNotificationDrivenOnReceiveHopsToTheMainThread() throws {
        let sites = try Self.unhoppedSites()
        #expect(sites.found >= 15, "only \(sites.found) .onReceive(NotificationCenter…) sites found: the search is stale")
        #expect(sites.unhopped.isEmpty, "\(sites.unhopped.count) of \(sites.found) sites run on the posting thread (no .receive(on: main)): \(sites.unhopped)")
    }

    @Test(arguments: [
        ("PersonalDictionariesModel", "PersonalDictionariesSettings.swift"),
        ("WeekStatsPageModel", "WeekStatsSettings.swift"),
        ("MCPServerLister", "MCPServersSettings.swift"),
        ("SettingsReportDraft", "ReportIssueSheet.swift"),
    ])
    func eachModelAWindowObservesIsWatchedForOffMainPublishes(model: String, file: String) throws {
        let folder = AuditCSource.root.appendingPathComponent("Sources/AllInOneIME")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }
        var made = 0, watched = 0
        for name in names {
            let code = try AuditCSource.code("Sources/AllInOneIME/\(name)")
            made += code.components(separatedBy: "\(model)(").count - 1
            watched += code.components(separatedBy: "OffMainPublishLog.watched(\(model)(").count - 1
        }
        #expect(made > 0, "\(model) (\(file)) is never made: the test is stale")
        #expect(watched >= 1, "\(model) is made \(made) time(s) in Sources/AllInOneIME, none as OffMainPublishLog.watched(\(model)(…))")
    }
}
