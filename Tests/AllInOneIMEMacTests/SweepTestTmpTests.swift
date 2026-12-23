import Foundation
import Testing

@Suite(.removesItsScratch)
struct SweepTestTmpTests {
    static let hour: TimeInterval = 3600
    static let folders = [
        "settings-off-main", "freeze362-notification", "review076second-child", "offmain-child", "otherappfield-child",
        "otherapppoll-child", "fieldchange-child", "review076p2-child", "fieldcode-child", "webview-selection-child",
        "fielddrop-child", "spellchecker-child", "appswitch-child", "obsidian-child", "keptfield-child", "settings120-child",
        "settings121-child", "candidate-panel-layout", "candidate-panel-presence", "candidate-panel-accessibility", "panel-steady",
        "panel-height", "anchor-reentrancy", "anchor-reentrancy-home", "anchor-reentrancy-child", "source-compiler",
        "source-compiler-no_saved_state", "source-compiler-secure_input_off", "InstantFilesTests", "clipboard-history", "handoff",
        "handoff-child", "ai-sign-in-cache", "AllInOneIME-aws-samples", "settings-v2", "rime-user", "rime-log",
    ]

    let temporary: URL

    init() throws {
        temporary = TestScratch.temporary("sweep-test-tmp-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
    }

    @Test func everyNameTheTestsLeaveGoesOnceItIsOlderThanSixHours() throws {
        let old = try Self.folders.map { try make("\($0)-\(UUID().uuidString)", hoursAgo: 7) }
        let young = try Self.folders.map { try make("\($0)-\(UUID().uuidString)", hoursAgo: 5) }
        try sweep()
        let left = try left()
        #expect(left == Set(young), "swept too early: \(Set(young).subtracting(left)), left: \(left.intersection(old))")
    }

    @Test func anOldFolderAnythingInsideJustChangedStays() throws {
        let name = "settings-off-main-\(UUID().uuidString)"
        _ = try make(name, hoursAgo: 7)
        let inside = temporary.appendingPathComponent("\(name)/home/deep", isDirectory: true)
        try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
        try date(temporary.appendingPathComponent(name), hoursAgo: 7)
        try sweep()
        #expect(try left() == [name])
    }

    @Test func mktempsFoldersGoAfterADayAndOtherProgramsNamesNever() throws {
        _ = try make("tmp.Ab3dEf6hIj", hoursAgo: 25)
        let stay = [try make("tmp.Kl3dEf6hIj", hoursAgo: 23), try make("tmp.notes", hoursAgo: 48),
                    try make("handoff-of-another-program", hoursAgo: 48), try make("com.apple.\(UUID().uuidString)", hoursAgo: 48)]
        try sweep()
        #expect(try left() == Set(stay))
    }

    @Test func swiftsSharedFolderLosesItsOldFilesOnly() throws {
        let shared = temporary.appendingPathComponent("swift-generated-sources", isDirectory: true)
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        for (name, hours) in [("old.swift", 7.0), ("young.swift", 5.0)] {
            let file = shared.appendingPathComponent(name)
            try Data().write(to: file)
            try date(file, hoursAgo: hours)
        }
        try date(shared, hoursAgo: 7)
        try sweep()
        #expect(try FileManager.default.contentsOfDirectory(atPath: shared.path) == ["young.swift"])
    }

    func make(_ name: String, hoursAgo hours: Double) throws -> String {
        let folder = temporary.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try date(folder, hoursAgo: hours)
        return name
    }

    func date(_ url: URL, hoursAgo hours: Double) throws {
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-hours * Self.hour)], ofItemAtPath: url.path)
    }

    func left() throws -> Set<String> { Set(try FileManager.default.contentsOfDirectory(atPath: temporary.path)) }

    func sweep() throws {
        let process = Process()
        process.executableURL = CoreCheckout.repository.appendingPathComponent("Scripts/sweep-test-tmp.sh")
        process.environment = ProcessInfo.processInfo.environment
            .merging(["TMPDIR": temporary.path, CoreCheckout.variable: try CoreCheckout.require().path]) { $1 }
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationReason == .exit && process.terminationStatus == 0)
    }
}
