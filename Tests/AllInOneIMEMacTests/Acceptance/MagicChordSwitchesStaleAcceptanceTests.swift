import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

struct MagicChordSwitchesStaleAcceptanceTests {
    typealias Switches = MagicChordSwitchesAcceptanceTests
    typealias Writer = SymbolicHotkeyWriterAcceptanceTests

    static let commandSpaceParameters = [32, 49, 1_048_576]

    struct SetFailed: Error {}

    final class FailableDomain: SymbolicHotkeyDomain, @unchecked Sendable {
        private let lock = NSLock()
        private var value: [String: Any]
        private var accepted = Int.max

        init(_ value: [String: Any]) { self.value = value }

        func failAfter(_ sets: Int) { lock.withLock { accepted = sets } }

        func work() { lock.withLock { accepted = Int.max } }

        func copy() -> Any? { lock.withLock { value } }

        func set(_ value: [String: Any]) throws {
            try lock.withLock {
                guard accepted > 0 else { throw SetFailed() }
                accepted -= 1
                self.value = value
            }
        }

        func holds(_ entry: [String: Any], id: Int) -> Bool {
            guard let current = (copy() as? [String: Any])?[String(id)] as? [String: Any] else { return false }
            return NSDictionary(dictionary: current).isEqual(to: entry)
        }
    }

    static let otherCombinations: [[Int]] = [
        [107, 40, 1_048_576],
        [32, 49, 524_288],
        [32, 49, 262_144],
        [32, 49, 1_179_648],
        [32, 49, 0],
    ]

    static func rig(_ entries: [Int: Data]) -> (switches: MagicChordSwitches, writer: Switches.FakeHotkeyWriter,
                                                store: Switches.FakeTurnedOffStore) {
        let writer = Switches.FakeHotkeyWriter(), store = Switches.FakeTurnedOffStore()
        writer.entries = entries
        return (MagicChordSwitches(writer: writer, store: store), writer, store)
    }

    @Test(arguments: otherCombinations)
    func aStoredShortcutThatIsNowAnotherCombinationIsNotTurnedOff(stored: [Int]) throws {
        let entry = try Switches.entry(enabled: true, parameters: stored)
        let (switches, writer, store) = Self.rig([64: entry])
        let records = try switches.turnOff(ids: [64], for: Switches.commandSpace,
                                           parameters: { _ in Self.commandSpaceParameters })
        #expect(writer.writes.isEmpty && writer.entries[64] == entry, "shortcut 64 is now \(stored), not ⌘Space: nothing may be written")
        #expect(records.isEmpty, "shortcut 64 is now \(stored): it must not be returned as turned off")
        #expect(store.records.isEmpty, "shortcut 64 is now \(stored): no record may be saved")
    }

    @Test(arguments: [[60, 64], [64, 60]])
    func aChangedShortcutDoesNotStopTheOthersFromBeingTurnedOff(ids: [Int]) throws {
        let changed = try Switches.entry(enabled: true, parameters: [32, 49, 524_288])
        let matching = try Switches.entry(enabled: true, parameters: Self.commandSpaceParameters)
        let (switches, writer, store) = Self.rig([60: changed, 64: matching])
        let records = try switches.turnOff(ids: ids, for: Switches.commandSpace, parameters: { _ in nil })
        #expect(writer.writes == [64] && writer.entries[60] == changed, "only 64 is still ⌘Space, wrote \(writer.writes)")
        #expect(try !Switches.parsed(writer.entries[64]).enabled, "64 is still ⌘Space and must be turned off")
        #expect(records.map(\.id) == [64], "only 64 may be returned, got \(records.map(\.id))")
        #expect(store.records.map(\.id) == [64], "only 64 may be recorded, got \(store.records.map(\.id))")
    }

    @Test func aShortcutAlreadyDisabledIsNotTurnedOffOrRecorded() throws {
        let entry = try Switches.entry(enabled: false, parameters: Self.commandSpaceParameters)
        let (switches, writer, store) = Self.rig([64: entry])
        let records = try switches.turnOff(ids: [64], for: Switches.commandSpace,
                                           parameters: { _ in Self.commandSpaceParameters })
        #expect(writer.writes.isEmpty && writer.entries[64] == entry, "a disabled shortcut must not be written")
        #expect(records.isEmpty && store.records.isEmpty,
                "a shortcut we did not turn off must not be recorded, or a restore would turn it on")
    }

    @Test func aShortcutWithNoStoredEntryAndMatchingDefaultsIsTurnedOff() throws {
        let (switches, writer, store) = Self.rig([:])
        let records = try switches.turnOff(ids: [64], for: Switches.commandSpace,
                                           parameters: { _ in Self.commandSpaceParameters })
        let now = try Switches.parsed(writer.entries[64])
        #expect(!now.enabled && now.parameters == Self.commandSpaceParameters, "the default ⌘Space must be turned off, got \(now)")
        #expect(records.map(\.id) == [64] && store.records == records, "the turned-off default must be recorded")
    }

    @Test(arguments: otherCombinations)
    func aShortcutWithNoStoredEntryAndOtherDefaultsIsNotTurnedOff(defaults: [Int]) throws {
        let (switches, writer, store) = Self.rig([:])
        let records = try switches.turnOff(ids: [64], for: Switches.commandSpace, parameters: { _ in defaults })
        #expect(writer.writes.isEmpty, "the default \(defaults) is not ⌘Space: nothing may be written")
        #expect(records.isEmpty && store.records.isEmpty, "the default \(defaults) is not ⌘Space: nothing may be recorded")
    }

    @Test func theSystemWriterThrowsOnTheDomainsError() throws {
        let domain = FailableDomain(Writer.readable)
        domain.failAfter(0)
        let writer = SystemSymbolicHotkeyWriter(domain: domain, activate: {})
        #expect(throws: SetFailed.self, "write must throw the error of the domain") {
            try writer.write(try Writer.data(Writer.replacement), id: 64)
        }
        #expect(throws: SetFailed.self, "removing an entry must throw the error of the domain") {
            try writer.write(nil, id: 64)
        }
    }

    static func turnedOffOnAFailableDomain() throws -> (switches: MagicChordSwitches, domain: FailableDomain,
                                                       store: Switches.FakeTurnedOffStore) {
        let domain = FailableDomain(Writer.readable), store = Switches.FakeTurnedOffStore()
        let switches = MagicChordSwitches(writer: SystemSymbolicHotkeyWriter(domain: domain, activate: {}), store: store)
        _ = try switches.turnOff(ids: [64], for: Switches.commandSpace, parameters: { _ in nil })
        return (switches, domain, store)
    }

    @Test func aRestoreThatCannotBeSetKeepsItsRecord() throws {
        let (switches, domain, store) = try Self.turnedOffOnAFailableDomain()
        let records = store.records
        domain.failAfter(0)
        let restored = switches.restore(keeping: nil)
        #expect(restored.isEmpty, "a shortcut that could not be set must not be reported restored, got \(restored)")
        #expect(records.count == 1 && store.records == records, "the record must stay for a later restore, got \(store.records)")
    }

    @Test func aLaterRestoreAfterAFailedOnePutsTheOriginalEntryBack() throws {
        let (switches, domain, store) = try Self.turnedOffOnAFailableDomain()
        domain.failAfter(0)
        _ = switches.restore(keeping: nil)
        domain.work()
        let restored = switches.restore(keeping: nil)
        #expect(restored == [64], "the later restore must restore 64, got \(restored)")
        #expect(domain.holds(Writer.second, id: 64), "the original entry of 64 must be back")
        #expect(store.records.isEmpty, "the record must be removed after the restore, got \(store.records)")
    }

    @Test func aTurnOffThatCannotBeSetThrowsAndRecordsNothing() throws {
        let domain = FailableDomain(Writer.readable), store = Switches.FakeTurnedOffStore()
        let switches = MagicChordSwitches(writer: SystemSymbolicHotkeyWriter(domain: domain, activate: {}), store: store)
        domain.failAfter(0)
        #expect(throws: SetFailed.self, "turnOff must throw the error of the domain") {
            try switches.turnOff(ids: [64], for: Switches.commandSpace, parameters: { _ in nil })
        }
        #expect(store.records.isEmpty, "a shortcut that was not turned off must not be recorded")
        #expect(domain.holds(Writer.second, id: 64), "64 must stay as it was")
    }

    @Test func aTurnOffThatFailsPartwayRecordsOnlyWhatWasSet() throws {
        let other = Writer.plist(enabled: true, parameters: Self.commandSpaceParameters)
        let domain = FailableDomain(["64": Writer.second, "65": other]), store = Switches.FakeTurnedOffStore()
        let switches = MagicChordSwitches(writer: SystemSymbolicHotkeyWriter(domain: domain, activate: {}), store: store)
        domain.failAfter(1)
        #expect(throws: SetFailed.self, "turnOff must throw the error of the second set") {
            try switches.turnOff(ids: [64, 65], for: Switches.commandSpace, parameters: { _ in nil })
        }
        #expect(store.records.map(\.id) == [64], "only 64 was turned off, recorded \(store.records.map(\.id))")
        #expect(domain.holds(other, id: 65), "65 must stay as it was")
    }
}
