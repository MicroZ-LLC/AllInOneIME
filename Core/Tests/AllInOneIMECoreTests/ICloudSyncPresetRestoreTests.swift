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
}
