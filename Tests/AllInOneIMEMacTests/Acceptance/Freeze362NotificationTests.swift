import Foundation
import Testing

// Issue #362 (0.7.7), decision (c) (analysis item 3), the source-reading part. A SwiftUI `.onReceive(NotificationCenter…)`
// without `.receive(on:)` runs its closure, and so changes the view's state, on the thread that posted the notification.
// Off the main thread that is what makes SwiftUI update a window's view graph on the writing thread, where an exception
// can leave SwiftUI's lock taken (the freeze). The posters found are on the main thread today; nothing enforces it.
// Wanted: every `.onReceive(NotificationCenter.default.publisher(…))` in Sources/AllInOneIME hops to the main thread with
// `.receive(on: RunLoop.main)` (or `DispatchQueue.main`), as SettingsWindow's `.allInOneIMEConfigChanged` site already does:
// the sites in SettingsWindow.swift (~2433-2457), PluginCompletionsSettings.swift (~258, ~412), CommandSuggestionsEditor.swift
// (~164), CodeInputSettings.swift (~137) and every other of the same shape (VoiceInputSettings, SuggestionsSettings,
// ClipboardHistorySettings, ExtensionSourcesSettings, ClaudeSessionSettings, StartPermissionsCard, WeekStatsSettings,
// PrivacySettings were found too). A behavioural test of each site is impractical (the views need their pages, models and
// the whole app); Freeze362NotificationHopTests hosts the Settings window and posts from a thread of its own, and this
// file's source reading covers every site.
//
// And `OffMainPublishLog.watched(…)` wraps where each model a window observes is made: PersonalDictionariesModel,
// WeekStatsPageModel, MCPServerLister and SettingsReportDraft weren't (the way the others are:
// `OffMainPublishLog.watched(Model(…))`).
struct Freeze362NotificationTests {
    /// Each `.onReceive(NotificationCenter…)` site in the executable that doesn't hop to the main thread: "file:line".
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
                // The publisher expression: up to the closure's brace.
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
        // (MCPServerLister's `sample`, a preview's, needn't be watched: at least the one a window owns.)
        #expect(watched >= 1, "\(model) is made \(made) time(s) in Sources/AllInOneIME, none as OffMainPublishLog.watched(\(model)(…))")
    }
}
