import Foundation
import Testing
@testable import AllInOneIMECore

/// A preset put back to its default on one Mac reaches the others: with no preset edited, `presetCommands` leaves the
/// config file, and the other Macs take that removal in rather than refusing it.
@Suite(.serialized)
struct ICloudSyncPresetRestoreTests {
    let t0 = SyncRig.t0
    func t(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

    @Test func aDeletedPresetAddedBackComesBackOnTheOtherMac() throws {
        let rig = try SyncRig()
        let a = try rig.mac("A"), b = try rig.mac("B")
        a.sync(at: t(0))
        b.sync(at: t(1))
        try a.edit(at: t(2)) { $0.presetCommands["translate"] = PresetOverride(deleted: true) }
        a.sync(at: t(3))
        b.sync(at: t(4))
        #expect(try b.config().presetCommands["translate"]?.deleted == true)
        // Added back on A: no preset differs from its default any more.
        try a.edit(at: t(5)) { $0.presetCommands["translate"] = nil }
        #expect(a.sync(at: t(6)).uploaded == ["presetCommands"])
        let report = b.sync(at: t(7))
        #expect(report.refused.isEmpty && report.applied == ["presetCommands"])
        #expect(try b.config().presetCommands.isEmpty)
    }

    @Test func theOnlyPresetEditedRestoredToItsDefaultOnTheOtherMacToo() throws {
        let rig = try SyncRig()
        let a = try rig.mac("A") { $0.presetCommands["improve"] = PresetOverride(prompt: "Shorter.") }
        let b = try rig.mac("B")
        a.sync(at: t(0))
        b.sync(at: t(1))
        #expect(try b.config().presetCommands["improve"]?.prompt == "Shorter.")
        try a.edit(at: t(2)) { $0.presetCommands["improve"] = nil }
        a.sync(at: t(3))
        let report = b.sync(at: t(4))
        #expect(report.refused.isEmpty)
        #expect(try b.config().presetCommands.isEmpty)
    }

    /// A later version's preset (unknown here) stays in iCloud and on the other Macs when this Mac, before it came down,
    /// restores the only preset it edited: what goes up is the later version's preset alone, not the removal of them all.
    @Test func aLaterVersionsPresetOutlivesTheOnlyPresetEditedRestored() throws {
        let rig = try SyncRig()
        let a = try rig.mac("A") { $0.presetCommands["improve"] = PresetOverride(prompt: "Shorter.") }
        let b = try rig.mac("B")
        a.sync(at: t(0))
        b.sync(at: t(1))
        a.sync(at: t(2))
        let later: [String: Any] = ["improve": ["prompt": "Shorter."], "futurePreset": ["prompt": "later"]]
        try put(rig, ["presetCommands": later], at: t(5), by: "NEWER")
        b.sync(at: t(6))
        try a.edit(at: t(7)) { $0.presetCommands["improve"] = nil }
        #expect(a.sync(at: t(8)).uploaded == ["presetCommands"])
        let future: AIConfig.JSONValue = .object(["prompt": .string("later")])
        #expect(try entry(rig, "presetCommands")?.value == .object(["futurePreset": future]))
        let report = b.sync(at: t(9))
        #expect(report.refused.isEmpty && report.applied == ["presetCommands"])
        let presets = try #require(try object(b.configURL)["presetCommands"] as? [String: [String: Any]])
        #expect(presets.keys.sorted() == ["futurePreset"] && presets["futurePreset"]?["prompt"] as? String == "later")
        // A has nothing more to send: what went up is its change as this version wrote it.
        #expect(a.sync(at: t(10)).uploaded.isEmpty)
    }

    /// The later version's own removal (no preset edited there any more, its own too) is taken in whole: the presets this
    /// version doesn't know go with it, and never come back up from here.
    @Test func aLaterVersionsRemovalOfEveryPresetTakesItsPresetsAlong() throws {
        let rig = try SyncRig()
        let a = try rig.mac("A") { $0.presetCommands["improve"] = PresetOverride(prompt: "Shorter.") }
        let b = try rig.mac("B")
        a.sync(at: t(0))
        b.sync(at: t(1))
        let later: [String: Any] = ["improve": ["prompt": "Shorter."], "futurePreset": ["prompt": "later"]]
        try put(rig, ["presetCommands": later], at: t(5), by: "NEWER")
        b.sync(at: t(6))
        #expect(try b.config().presetCommands["futurePreset"]?.prompt == "later")
        try put(rig, ["presetCommands": NSNull()], at: t(7), by: "NEWER")
        let report = b.sync(at: t(8))
        #expect(report.refused.isEmpty && report.applied == ["presetCommands"])
        #expect(try object(b.configURL)["presetCommands"] == nil)
        #expect(b.sync(at: t(9)).uploaded.isEmpty)
        #expect(try entry(rig, "presetCommands").map { $0.value == nil } == true)
    }

    private func object(_ url: URL) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    private func entry(_ rig: SyncRig, _ key: String) throws -> ICloudSync.Entry? {
        let data = try Data(contentsOf: rig.folder.url.appendingPathComponent(ICloudSync.settingsFile))
        return try ICloudSync.RemoteSettings.parse(data).entries[key]
    }

    /// `entries` put into iCloud's settings as another Mac (`by`) wrote them at `date`; `NSNull()`: removed there.
    private func put(_ rig: SyncRig, _ entries: [String: Any], at date: Date, by: String) throws {
        let url = rig.folder.url.appendingPathComponent(ICloudSync.settingsFile)
        var file = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        for (key, value) in entries {
            let stamp: [String: Any] = ["modified": ICloudSync.dateText(date), "by": by]
            file[key] = stamp.merging(value is NSNull ? ["deleted": true] : ["value": value]) { old, _ in old }
        }
        try JSONSerialization.data(withJSONObject: file).write(to: url)
    }
}
