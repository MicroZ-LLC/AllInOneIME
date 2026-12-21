import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

struct SymbolicHotkeyWriterAcceptanceTests {
    typealias Switches = MagicChordSwitchesAcceptanceTests

    final class FakeDomain: SymbolicHotkeyDomain, @unchecked Sendable {
        private let lock = NSLock()
        private let value: Any?
        private var written: [[String: Any]] = []

        init(_ value: Any?) { self.value = value }

        var sets: [[String: Any]] { lock.withLock { written } }

        func copy() -> Any? { value }

        func set(_ value: [String: Any]) { lock.withLock { written.append(value) } }
    }

    final class Count: @unchecked Sendable {
        private let lock = NSLock()
        private var number = 0
        var value: Int { lock.withLock { number } }
        func increment() { lock.withLock { number += 1 } }
    }

    static func plist(enabled: Bool, parameters: [Int]) -> [String: Any] {
        ["enabled": enabled, "value": ["parameters": parameters, "type": "standard"] as [String: Any]]
    }

    static var first: [String: Any] { plist(enabled: true, parameters: [32, 49, 262_144]) }
    static var second: [String: Any] { plist(enabled: true, parameters: [32, 49, 1_048_576]) }
    static var third: [String: Any] { plist(enabled: false, parameters: [32, 49, 524_288]) }
    static var replacement: [String: Any] { plist(enabled: false, parameters: [32, 49, 1_048_576]) }

    static var readable: [String: Any] { ["60": first, "64": second, "65": third] }

    static func data(_ plist: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    }

    static func writer(_ domain: FakeDomain, _ activations: Count = Count()) -> SystemSymbolicHotkeyWriter {
        SystemSymbolicHotkeyWriter(domain: domain, activate: { activations.increment() })
    }

    static let unreadableLabels = ["nil", "empty", "a string", "an array"]

    static func unreadable(_ label: String) -> Any? {
        switch label {
        case "empty": return [String: Any]()
        case "a string": return "not a dictionary"
        case "an array": return [1, 2, 3]
        default: return nil
        }
    }

    @Test(arguments: unreadableLabels)
    func aBadReadThrowsAndWritesNothing(label: String) throws {
        let domain = FakeDomain(Self.unreadable(label))
        let writer = Self.writer(domain)
        #expect(throws: SystemSymbolicHotkeyWriter.Unreadable.self) { try writer.write(try Self.data(Self.replacement), id: 64) }
        #expect(throws: SystemSymbolicHotkeyWriter.Unreadable.self) { try writer.write(nil, id: 64) }
        #expect(throws: SystemSymbolicHotkeyWriter.Unreadable.self) { try writer.entry(id: 64) }
        #expect(domain.sets.isEmpty, "\(label)")
    }

    @Test func writingOneIdChangesOnlyThatKey() throws {
        let domain = FakeDomain(Self.readable)
        let writer = Self.writer(domain)
        try writer.write(try Self.data(Self.replacement), id: 64)
        #expect(domain.sets.count == 1)
        let written = try #require(domain.sets.first)
        #expect(Set(written.keys) == ["60", "64", "65"])
        #expect(NSDictionary(dictionary: written["60"] as? [String: Any] ?? [:]).isEqual(to: Self.first))
        #expect(NSDictionary(dictionary: written["65"] as? [String: Any] ?? [:]).isEqual(to: Self.third))
        #expect(NSDictionary(dictionary: written["64"] as? [String: Any] ?? [:]).isEqual(to: Self.replacement))
    }

    @Test func writingNilRemovesOnlyThatKey() throws {
        let domain = FakeDomain(Self.readable)
        let writer = Self.writer(domain)
        try writer.write(nil, id: 65)
        #expect(domain.sets.count == 1)
        let written = try #require(domain.sets.first)
        #expect(Set(written.keys) == ["60", "64"])
        #expect(NSDictionary(dictionary: written).isEqual(to: NSDictionary(dictionary: ["60": Self.first, "64": Self.second])))
    }

    @Test func writingANewIdAddsOnlyThatKey() throws {
        let domain = FakeDomain(Self.readable)
        try Self.writer(domain).write(try Self.data(Self.replacement), id: 27)
        let written = try #require(domain.sets.first)
        #expect(Set(written.keys) == ["27", "60", "64", "65"])
        #expect(NSDictionary(dictionary: written["64"] as? [String: Any] ?? [:]).isEqual(to: Self.second))
    }

    @Test func anEntryIsReadAsItIsAndAMissingOneIsNil() throws {
        let writer = Self.writer(FakeDomain(Self.readable))
        let entry = try #require(try writer.entry(id: 64))
        let parsed = try #require(try PropertyListSerialization.propertyList(from: entry, options: [], format: nil) as? NSDictionary)
        #expect(parsed.isEqual(to: Self.second))
        #expect(try writer.entry(id: 99) == nil)
    }

    @Test func activateCallsTheInjectedActivationOnce() throws {
        let count = Count()
        let writer = Self.writer(FakeDomain(Self.readable), count)
        #expect(count.value == 0)
        try writer.activate()
        #expect(count.value == 1)
    }

    @Test(arguments: unreadableLabels)
    func turningOffOverABadReadThrowsAndTouchesNothing(label: String) throws {
        let domain = FakeDomain(Self.unreadable(label)), activations = Count(), store = Switches.FakeTurnedOffStore()
        let switches = MagicChordSwitches(writer: Self.writer(domain, activations), store: store)
        #expect(throws: (any Error).self) {
            try switches.turnOff(ids: [64], for: Switches.commandSpace, parameters: { _ in [32, 49, 1_048_576] })
        }
        #expect(store.records.isEmpty)
        #expect(activations.value == 0)
        #expect(domain.sets.isEmpty)
    }

    @Test func turningOffOverAGoodReadWritesOnlyItsIdAndActivatesOnce() throws {
        let domain = FakeDomain(Self.readable), activations = Count(), store = Switches.FakeTurnedOffStore()
        let switches = MagicChordSwitches(writer: Self.writer(domain, activations), store: store)
        let records = try switches.turnOff(ids: [64], for: Switches.commandSpace, parameters: { _ in nil })
        #expect(records.count == 1 && store.records == records)
        #expect(activations.value == 1 && domain.sets.count == 1)
        let written = try #require(domain.sets.first)
        #expect(NSDictionary(dictionary: written["60"] as? [String: Any] ?? [:]).isEqual(to: Self.first))
        #expect(NSDictionary(dictionary: written["65"] as? [String: Any] ?? [:]).isEqual(to: Self.third))
    }
}
