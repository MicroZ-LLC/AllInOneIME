import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

struct MagicChordRecheckAcceptanceTests {
    typealias Switches = MagicChordSwitchesAcceptanceTests

    static let commandSpace = KeyShortcut(keyCode: 0x31, modifiers: .command, name: "⌘Space")
    static let raycast = MagicChordTaker(kind: .app(bundleID: "com.raycast.macos"), name: "Raycast")

    struct FakeTakers: MagicChordTakers {
        var found: [MagicChordTaker]
        func takers(of chord: KeyShortcut) -> [MagicChordTaker] { found }
    }

    struct Rig {
        let recheck: MagicChordRecheck
        let writer: Switches.FakeHotkeyWriter
        let store: Switches.FakeTurnedOffStore
        let before: Data
    }

    static func rig(takers: [MagicChordTaker] = []) throws -> Rig {
        let (switches, writer, store, before) = try Switches.spotlightRig()
        _ = try switches.turnOff(ids: [64], for: commandSpace, parameters: { _ in nil })
        return Rig(recheck: MagicChordRecheck(switches: switches, takers: FakeTakers(found: takers)), writer: writer,
                   store: store, before: before)
    }

    static func config(_ chord: KeyShortcut?) -> Config {
        var config = Config.default
        config.magicChord = chord
        return config
    }

    @Test func aConfigThatCouldNotBeReadTurnsNothingBackOn() throws {
        let rig = try Self.rig()
        let (writes, activations, records) = (rig.writer.writes.count, rig.writer.activations, rig.store.records)
        #expect(rig.recheck.run(nil) == nil)
        #expect(rig.writer.writes.count == writes && rig.writer.activations == activations, "nothing is written or activated")
        #expect(rig.store.records == records && records.count == 1, "the record stays")
    }

    @Test func aValidConfigWithoutAChordTurnsItBackOn() throws {
        let rig = try Self.rig()
        let activations = rig.writer.activations
        #expect(rig.recheck.run(Self.config(nil)) == nil)
        #expect(rig.writer.entries[64] == rig.before, "the old entry is written back")
        #expect(rig.writer.activations == activations + 1 && rig.store.records.isEmpty)
    }

    @Test func theSameChordKeepsTheRecordAndIsChecked() throws {
        let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: "Spotlight")
        let taken = try Self.rig(takers: [spotlight])
        let (writes, activations) = (taken.writer.writes.count, taken.writer.activations)
        #expect(taken.recheck.run(Self.config(Self.commandSpace)) == .taken([spotlight]))
        #expect(taken.writer.writes.count == writes && taken.writer.activations == activations && taken.store.records.count == 1)

        let free = try Self.rig()
        #expect(free.recheck.run(Self.config(Self.commandSpace)) == .free)
        #expect(free.store.records.count == 1)
    }

    @Test func aChordTheRulesRefuseIsReportedAndTheOldOneTurnedBackOn() throws {
        let rig = try Self.rig(takers: [Self.raycast])
        let shiftA = KeyShortcut(keyCode: 0x00, modifiers: .shift, name: "⇧A")
        #expect(rig.recheck.run(Self.config(shiftA)) == .refused(.shiftTypes))
        #expect(rig.writer.entries[64] == rig.before && rig.store.records.isEmpty)
    }

    @Test func theActionKeyIsRefusedFromTheConfig() throws {
        let rig = try Self.rig()
        var config = Self.config(Self.commandSpace)
        config.actionKey = .shortcut(Self.commandSpace)
        #expect(rig.recheck.run(config) == .refused(.actionKey))
    }
}
