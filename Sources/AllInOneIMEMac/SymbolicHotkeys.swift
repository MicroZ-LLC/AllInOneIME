import AllInOneIMECore
import Carbon
import Foundation

public struct SymbolicHotkey: Equatable, Sendable {
    public var id: Int?
    public var keyCode: UInt16
    public var modifiers: Modifiers
    public var enabled: Bool

    public init(id: Int?, keyCode: UInt16, modifiers: Modifiers, enabled: Bool) {
        self.id = id
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.enabled = enabled
    }
}

public enum SymbolicHotkeys {
    static let kinds: Modifiers = [.shift, .control, .option, .command]
    static let carbonFlags: [(Int, Modifiers)] = [(256, .command), (512, .shift), (2048, .option), (4096, .control)]
    static let eventFlags: [(Int, Modifiers)] = [(0x20000, .shift), (0x40000, .control), (0x80000, .option), (0x100000, .command)]

    public static func fromCopied(_ entries: [[String: Any]]) -> [SymbolicHotkey] {
        entries.compactMap { entry in
            guard let code = (entry["kHISymbolicHotKeyCode"] as? NSNumber)?.intValue, (0...0xFFFF).contains(code),
                let flags = (entry["kHISymbolicHotKeyModifiers"] as? NSNumber)?.intValue
            else { return nil }
            let enabled = (entry["kHISymbolicHotKeyEnabled"] as? NSNumber)?.boolValue ?? false
            return SymbolicHotkey(id: nil, keyCode: UInt16(code), modifiers: modifiers(flags, table: carbonFlags), enabled: enabled)
        }
    }

    public static func fromPreferences(_ appleSymbolicHotKeys: [String: Any]) -> [SymbolicHotkey] {
        appleSymbolicHotKeys.compactMap { identifier, value in
            guard let id = Int(identifier), let entry = value as? [String: Any] else { return nil }
            let enabled = (entry["enabled"] as? NSNumber)?.boolValue ?? false
            if let parameters = parameters(id: id, preferences: appleSymbolicHotKeys), parameters.count >= 3,
                (0...0xFFFF).contains(parameters[1])
            {
                return SymbolicHotkey(
                    id: id, keyCode: UInt16(parameters[1]),
                    modifiers: modifiers(parameters[2], table: eventFlags), enabled: enabled)
            }
            guard var standard = defaults.first(where: { $0.id == id }) else { return nil }
            standard.enabled = enabled
            return standard
        }
        .sorted { ($0.id ?? 0) < ($1.id ?? 0) }
    }

    public static func parameters(id: Int, preferences: [String: Any]) -> [Int]? {
        guard let entry = preferences[String(id)] as? [String: Any], let value = entry["value"] as? [String: Any],
            let parameters = value["parameters"] as? [Any]
        else { return nil }
        let numbers = parameters.compactMap { ($0 as? NSNumber)?.intValue }
        return numbers.count == parameters.count ? numbers : nil
    }

    public static func defaultParameters(id: Int) -> [Int]? {
        guard let standard = standards.first(where: { $0.id == id }) else { return nil }
        let flags = eventFlags.filter { standard.modifiers.contains($0.1) }.reduce(0) { $0 | $1.0 }
        return [standard.ascii, Int(standard.keyCode), flags]
    }

    public static func takenIDs(_ chord: KeyShortcut, copied: [SymbolicHotkey], preferences: [SymbolicHotkey]) -> [Int]? {
        let code = MacKeyboard.keyCode(usage: chord.usage) ?? chord.keyCode
        let wanted = chord.modifiers.intersection(kinds)
        func same(_ hotkey: SymbolicHotkey) -> Bool { hotkey.keyCode == code && hotkey.modifiers.intersection(kinds) == wanted }
        guard copied.contains(where: { $0.enabled && same($0) }) else { return nil }
        let changed = Dictionary(preferences.compactMap { hotkey in hotkey.id.map { ($0, hotkey) } }) { $1 }
        let effective =
            defaults.compactMap { standard in standard.id.map { id in changed[id] ?? standard } }
            + preferences.filter { hotkey in !defaults.contains { $0.id == hotkey.id } }
        return effective.filter { $0.enabled && same($0) }.compactMap(\.id).sorted()
    }

    static func isShortcut(_ parameters: [Int], _ chord: KeyShortcut) -> Bool {
        guard parameters.count >= 3 else { return false }
        return parameters[1] == Int(MacKeyboard.keyCode(usage: chord.usage) ?? chord.keyCode)
            && modifiers(parameters[2], table: eventFlags) == chord.modifiers.intersection(kinds)
    }

    private static func modifiers(_ flags: Int, table: [(Int, Modifiers)]) -> Modifiers {
        table.filter { flags & $0.0 != 0 }.reduce(into: Modifiers()) { $0.formUnion($1.1) }
    }
}
