import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

struct MagicChordSwitchesAcceptanceTests {
    static let optionSpace = KeyShortcut(keyCode: 0x31, modifiers: .option, name: "⌥Space")
    static let commandSpace = KeyShortcut(keyCode: 0x31, modifiers: .command, name: "⌘Space")
    static let controlSpace = KeyShortcut(keyCode: 0x31, modifiers: .control, name: "⌃Space")

    struct WriteFailed: Error {}

    final class FakeHotkeyWriter: SymbolicHotkeyWriter, @unchecked Sendable {
        var entries: [Int: Data] = [:]
        var writes: [Int] = []
        var activations = 0
        var failsOnWrite = false
        var failsOnEntry = false
        var failsOnWriteOf: Int?

        func entry(id: Int) throws -> Data? {
            if failsOnEntry { throw WriteFailed() }
            return entries[id]
        }

        func write(_ entry: Data?, id: Int) throws {
            if failsOnWrite || failsOnWriteOf == id { throw WriteFailed() }
            writes.append(id)
            entries[id] = entry
        }

        func activate() throws { activations += 1 }
    }

    final class FakeTurnedOffStore: TurnedOffStore, @unchecked Sendable {
        var records: [TurnedOffHotkey] = []
        func load() -> [TurnedOffHotkey] { records }
        func save(_ records: [TurnedOffHotkey]) { self.records = records }
    }

    static func entry(enabled: Bool, parameters: [Int]) throws -> Data {
        let value: [String: Any] = ["enabled": enabled, "value": ["parameters": parameters, "type": "standard"] as [String: Any]]
        return try PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0)
    }

    static func parsed(_ data: Data?) throws -> (enabled: Bool, parameters: [Int]) {
        let plist = try PropertyListSerialization.propertyList(from: try #require(data), options: [], format: nil)
        let entry = try #require(plist as? [String: Any])
        let value = try #require(entry["value"] as? [String: Any])
        return (try #require(entry["enabled"] as? Bool), try #require(value["parameters"] as? [Int]))
    }

    static func spotlightRig() throws -> (switches: MagicChordSwitches, writer: FakeHotkeyWriter, store: FakeTurnedOffStore, before: Data) {
        let writer = FakeHotkeyWriter(), store = FakeTurnedOffStore()
        let before = try entry(enabled: true, parameters: [32, 49, 1_048_576])
        writer.entries[64] = before
        return (MagicChordSwitches(writer: writer, store: store), writer, store, before)
    }

    @Test func useItAnywayTurnsTheHotkeyOffAndRemembersIt() throws {
        let (switches, writer, store, before) = try Self.spotlightRig()
        let records = try switches.turnOff(ids: [64], for: Self.commandSpace, parameters: { _ in nil })
        let now = try Self.parsed(writer.entries[64])
        #expect(!now.enabled && now.parameters == [32, 49, 1_048_576], "\(now)")
        #expect(writer.activations == 1)
        #expect(store.records.count == 1 && records == store.records, "\(store.records)")
        let record = try #require(store.records.first)
        #expect(record.id == 64 && record.chord == Self.commandSpace && record.before == before && record.written == writer.entries[64])
    }

    @Test func aDefaultHotkeyTurnedOffIsRemovedOnRestore() throws {
        let writer = FakeHotkeyWriter(), store = FakeTurnedOffStore()
        let switches = MagicChordSwitches(writer: writer, store: store)
        _ = try switches.turnOff(ids: [60], for: Self.controlSpace, parameters: { $0 == 60 ? [32, 49, 262_144] : nil })
        let now = try Self.parsed(writer.entries[60])
        #expect(!now.enabled && now.parameters == [32, 49, 262_144], "\(now)")
        #expect(store.records.first?.before == nil)
        let activated = writer.activations
        let restored = switches.restore(keeping: Self.optionSpace)
        #expect(restored == [60])
        #expect(writer.entries[60] == nil, "the entry is removed again")
        #expect(writer.activations == activated + 1 && store.records.isEmpty)
    }

    @Test func changingTheChordAwayTurnsItBackOn() throws {
        let (switches, writer, store, before) = try Self.spotlightRig()
        _ = try switches.turnOff(ids: [64], for: Self.commandSpace, parameters: { _ in nil })
        #expect(switches.restore(keeping: Self.optionSpace) == [64])
        #expect(writer.entries[64] == before)
        let again = try Self.parsed(writer.entries[64])
        #expect(again.enabled && again.parameters == [32, 49, 1_048_576])
        #expect(store.records.isEmpty)
    }

    @Test func keepingTheSameChordRestoresNothing() throws {
        let (switches, writer, store, _) = try Self.spotlightRig()
        _ = try switches.turnOff(ids: [64], for: Self.commandSpace, parameters: { _ in nil })
        let (writes, activations) = (writer.writes.count, writer.activations)
        #expect(switches.restore(keeping: Self.commandSpace).isEmpty)
        #expect(writer.writes.count == writes && writer.activations == activations)
        #expect(store.records.count == 1)
    }

    @Test func removingTheChordTurnsItBackOn() throws {
        let (switches, writer, store, before) = try Self.spotlightRig()
        _ = try switches.turnOff(ids: [64], for: Self.commandSpace, parameters: { _ in nil })
        #expect(switches.restore(keeping: nil) == [64])
        #expect(writer.entries[64] == before && store.records.isEmpty)
    }

    @Test func aHotkeyChangedSinceIsLeftAlone() throws {
        let (switches, writer, store, _) = try Self.spotlightRig()
        _ = try switches.turnOff(ids: [64], for: Self.commandSpace, parameters: { _ in nil })
        let other = try Self.entry(enabled: true, parameters: [65535, 40, 1_048_576])
        writer.entries[64] = other
        let writes = writer.writes.count
        #expect(switches.restore(keeping: Self.optionSpace).isEmpty)
        #expect(writer.entries[64] == other && writer.writes.count == writes, "nobody else's setting is written")
        #expect(store.records.isEmpty, "the record is dropped")
    }

    @Test func aShortcutThatCannotBeReadIsNotTurnedOff() throws {
        let (switches, writer, store, before) = try Self.spotlightRig()
        writer.failsOnEntry = true
        #expect(throws: WriteFailed.self) { try switches.turnOff(ids: [64], for: Self.commandSpace, parameters: { _ in [32, 49, 1_048_576] }) }
        #expect(store.records.isEmpty && writer.writes.isEmpty && writer.activations == 0)
        writer.failsOnEntry = false
        #expect(writer.entries[64] == before)
    }

    @Test func aShortcutThatCannotBeReadOnRestoreKeepsItsRecord() throws {
        let (switches, writer, store, _) = try Self.spotlightRig()
        _ = try switches.turnOff(ids: [64], for: Self.commandSpace, parameters: { _ in nil })
        let (writes, activations, records) = (writer.writes.count, writer.activations, store.records)
        writer.failsOnEntry = true
        #expect(switches.restore(keeping: nil).isEmpty)
        #expect(store.records == records && records.count == 1, "the record stays for the next check")
        #expect(writer.writes.count == writes && writer.activations == activations)
        writer.failsOnEntry = false
        #expect(switches.restore(keeping: nil) == [64])
        #expect(store.records.isEmpty)
    }

    @Test func aPartialTurnOffStillActivatesOnceForWhatItWrote() throws {
        let (switches, writer, store, _) = try Self.spotlightRig()
        writer.failsOnWriteOf = 64
        #expect(throws: WriteFailed.self) {
            try switches.turnOff(ids: [60, 64], for: Self.commandSpace, parameters: { _ in [32, 49, 1_048_576] })
        }
        #expect(writer.writes == [60])
        #expect(store.records.map(\.id) == [60])
        #expect(writer.activations == 1)
    }

    @Test func aShortcutGoneAtTheTakeoverWhoseDefaultIsNotTheChordIsNotWritten() throws {
        let writer = FakeHotkeyWriter(), store = FakeTurnedOffStore()
        let switches = MagicChordSwitches(writer: writer, store: store)
        #expect(SymbolicHotkeys.defaultParameters(id: 64) == [32, 49, 1_048_576])
        let records = try switches.turnOff(ids: [64], for: Self.optionSpace) { SymbolicHotkeys.defaultParameters(id: $0) }
        #expect(records.isEmpty && store.records.isEmpty, "\(records)")
        #expect(writer.writes.isEmpty && writer.entries[64] == nil && writer.activations == 0)
    }

    static let physicalKeyKept: [KeyShortcut] = [
        KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: .command, name: "⌘ Space"),
        KeyShortcut(keyCode: 0x0A, usage: 0x2C, modifiers: .command, name: "⌘Space"),
        KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: [.command, .capsLock], name: "⌘Space"),
        KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: [.command, .leftCommand], name: "⌘Space"),
    ]

    @Test(arguments: physicalKeyKept)
    func theSamePhysicalKeyUnderAnotherNameRestoresNothing(kept: KeyShortcut) throws {
        let (switches, writer, store, _) = try Self.spotlightRig()
        _ = try switches.turnOff(ids: [64], for: KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: .command, name: "⌘Space"),
                                 parameters: { _ in nil })
        let (writes, activations) = (writer.writes.count, writer.activations)
        #expect(switches.restore(keeping: kept).isEmpty, "\(kept)")
        #expect(writer.writes.count == writes && writer.activations == activations && store.records.count == 1)
    }

    @Test(arguments: [KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: .option, name: "⌥Space"),
                      KeyShortcut(keyCode: 0x26, usage: 0x0D, modifiers: .command, name: "⌘J"),
                      KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: [.command, .shift], name: "⇧⌘Space")])
    func aDifferentKeyOrModifierKindRestores(kept: KeyShortcut) throws {
        let (switches, writer, store, before) = try Self.spotlightRig()
        _ = try switches.turnOff(ids: [64], for: KeyShortcut(keyCode: 0x31, usage: 0x2C, modifiers: .command, name: "⌘Space"),
                                 parameters: { _ in nil })
        #expect(switches.restore(keeping: kept) == [64], "\(kept)")
        #expect(writer.entries[64] == before && store.records.isEmpty)
    }

    @Test func aFailedWriteRemembersNothing() throws {
        let (switches, writer, store, before) = try Self.spotlightRig()
        writer.failsOnWrite = true
        #expect(throws: WriteFailed.self) { try switches.turnOff(ids: [64], for: Self.commandSpace, parameters: { _ in nil }) }
        #expect(store.records.isEmpty)
        #expect(writer.entries[64] == before)
    }

    @Test func theFlowsButtons() {
        let raycast = MagicChordTaker(kind: .app(bundleID: "com.raycast.macos"), name: "Raycast")
        let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: "Spotlight")
        #expect(MagicKeyFlow.buttons(for: .free).isEmpty)
        #expect(MagicKeyFlow.buttons(for: .refused(.shiftTypes)) == [.tryAnother])
        #expect(MagicKeyFlow.buttons(for: .taken([raycast])) == [.tryAnother, .useAnyway])
        #expect(MagicKeyFlow.buttons(for: .taken([spotlight])) == [.tryAnother, .useAnyway])
        #expect(MagicKeyFlow.useAnyway([spotlight]).ids == [64])
        #expect(MagicKeyFlow.useAnyway([spotlight]).names == ["Spotlight"])
        #expect(MagicKeyFlow.useAnyway([raycast]).ids.isEmpty)
    }
}
