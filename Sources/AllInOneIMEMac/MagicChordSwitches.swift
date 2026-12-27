import AllInOneIMECore
import Foundation
import os

public struct TurnedOffHotkey: Codable, Equatable, Sendable {
    public var id: Int
    public var chord: KeyShortcut
    public var before: Data?
    public var written: Data

    public init(id: Int, chord: KeyShortcut, before: Data?, written: Data) {
        self.id = id
        self.chord = chord
        self.before = before
        self.written = written
    }
}

public protocol SymbolicHotkeyWriter: Sendable {
    func entry(id: Int) throws -> Data?
    func write(_ entry: Data?, id: Int) throws
    func activate() throws
}

public protocol TurnedOffStore: Sendable {
    func load() -> [TurnedOffHotkey]
    func save(_ records: [TurnedOffHotkey])
}

public struct MagicChordSwitches: Sendable {
    private static let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "MagicChordSwitches")

    let writer: SymbolicHotkeyWriter
    let store: TurnedOffStore

    public init(writer: SymbolicHotkeyWriter, store: TurnedOffStore) {
        self.writer = writer
        self.store = store
    }

    public static var system: MagicChordSwitches {
        MagicChordSwitches(writer: SystemSymbolicHotkeyWriter(), store: UserDefaultsTurnedOffStore())
    }

    public func turnOff(ids: [Int], for chord: KeyShortcut, parameters: (Int) -> [Int]?) throws -> [TurnedOffHotkey] {
        var records: [TurnedOffHotkey] = []
        do {
            for id in ids {
                let before = try writer.entry(id: id)
                guard Self.isEnabled(before), let values = Self.parameters(of: before) ?? parameters(id),
                    SymbolicHotkeys.isShortcut(values, chord),
                    let written = Self.disabledEntry(parameters: values)
                else { continue }
                try writer.write(written, id: id)
                records.append(TurnedOffHotkey(id: id, chord: chord, before: before, written: written))
            }
        } catch {
            if !records.isEmpty {
                store.save(store.load() + records)
                activateAfterRestore()
            }
            throw error
        }
        guard !records.isEmpty else { return records }
        store.save(store.load() + records)
        try writer.activate()
        return records
    }

    public func restore(keeping chord: KeyShortcut?) -> [Int] {
        let records = store.load()
        let isKept = { (record: TurnedOffHotkey) in chord.map { Self.samePhysicalKey($0, record.chord) } ?? false }
        var kept = records.filter(isKept)
        var restored: [Int] = []
        for record in records where !isKept(record) {
            do {
                guard Self.same(try writer.entry(id: record.id), record.written) else { continue }
                try writer.write(record.before, id: record.id)
                restored.append(record.id)
            } catch {
                Self.log.error("could not turn macOS shortcut \(record.id) back on: \(error.localizedDescription)")
                kept.append(record)
            }
        }
        store.save(kept)
        if !restored.isEmpty { activateAfterRestore() }
        return restored
    }

    static func samePhysicalKey(_ one: KeyShortcut, _ other: KeyShortcut) -> Bool {
        let kinds: Modifiers = [.shift, .control, .option, .command]
        let sameKey =
            one.usage != 0 && other.usage != 0
            ? one.usage == other.usage
            : (one.usage == 0 || other.usage == 0) && one.keyCode == other.keyCode
        return sameKey && one.modifiers.intersection(kinds) == other.modifiers.intersection(kinds)
    }

    private func activateAfterRestore() {
        do {
            try writer.activate()
        } catch {
            Self.log.error("could not activate the restored macOS shortcuts: \(error.localizedDescription)")
        }
    }

    static func disabledEntry(parameters: [Int]) -> Data? {
        let value: [String: Any] = ["enabled": false, "value": ["parameters": parameters, "type": "standard"] as [String: Any]]
        return try? PropertyListSerialization.data(fromPropertyList: value, format: .xml, options: 0)
    }

    static func isEnabled(_ entry: Data?) -> Bool {
        guard entry != nil else { return true }
        return (plist(entry)?["enabled"] as? NSNumber)?.boolValue ?? false
    }

    static func parameters(of entry: Data?) -> [Int]? {
        guard let plist = plist(entry), let value = plist["value"] as? [String: Any],
            let numbers = value["parameters"] as? [NSNumber]
        else { return nil }
        return numbers.map(\.intValue)
    }

    static func plist(_ data: Data?) -> NSDictionary? {
        guard let data else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? NSDictionary
    }

    static func same(_ current: Data?, _ written: Data) -> Bool {
        guard let current else { return false }
        if current == written { return true }
        guard let one = plist(current), let two = plist(written) else { return false }
        return one.isEqual(two)
    }
}
