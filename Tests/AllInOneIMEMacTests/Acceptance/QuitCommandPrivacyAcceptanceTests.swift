import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMETestSupport
import Foundation
import Testing

/// Quit with edits still in the window. Read what the process left on disk before another launch can prune it.
struct QuitCommandPrivacyAcceptanceTests {
    @Test func deletedAndRenamedCommandsLoseTheirNamesOnQuit() throws {
        let root = StringCatalogTests.root
        let folder = TestScratch.temporary("quit-commands-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let sources = root.appendingPathComponent("Sources/AllInOneIME")
        let main = try InputMenuWritesTests.source("main.swift")
        let dispatch = try #require(main.range(of: "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"))
        let child = folder.appendingPathComponent("main.swift")
        try (String(main[..<dispatch.upperBound]) + Self.harness).write(to: child, atomically: true, encoding: .utf8)
        let others = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = folder.appendingPathComponent("quit-commands")
        let build = try SourceCompiler.compile(repository: root, sources: ["-j", "3", child.path] + others,
                                               executable: executable, timeout: 900)
        try #require(build.status == 0, "\(build.output)")
        let result = try ReviewUI076Process.run(executable, [folder.path], repository: root, timeout: 15)
        try #require(result.status == 0 && result.output.contains("quit complete"), "\(result.output)")

        let config = try Config.load(from: folder.appendingPathComponent("config.json"))
        try #require(WeekStats.ownCommandNames(config) == ["newname", "unchanged"])
        let file = folder.appendingPathComponent("AllInOneIME/usage.json")
        let usage = try String(contentsOf: file, encoding: .utf8)
        #expect(!usage.contains("deletedname"))
        #expect(!usage.contains("oldname"))
        #expect(usage.contains("unchanged"))
        let restored = WeekStatsStore(applicationSupportDirectory: folder)
        #expect(restored.stats.snapshot(for: .current).commandCount == 3)
    }

    private static let harness = #"""
    APIKeys.keychain = .inMemory()
    let folder = URL(fileURLWithPath: arguments[0], isDirectory: true)
    Config.selfTestURL = folder.appendingPathComponent("config.json")
    func command(_ name: String) -> CustomCommand { CustomCommand(name: name, type: .prompt, prompt: "Summarize") }
    var initial = Config.default
    initial.customCommands = ["deletedname", "oldname", "unchanged"].map(command)
    try initial.write()
    let counts = WeekStatsStore(applicationSupportDirectory: folder)
    WeekStatsShared.store = counts
    for name in WeekStats.ownCommandNames(initial) {
        counts.stats.recordCommand(id: name, source: .own, bundleID: nil, usedAI: false)
    }
    WeekStatsShared.keepOwnCommands()
    MainActor.assumeIsolated {
        SettingsWindow.shared.settings.config.customCommands = ["newname", "unchanged"].map(command)
    }
    finishQuit {
        print("quit complete")
        fflush(stdout)
        _exit(0)
    }
    RunLoop.main.run()
    """#
}
