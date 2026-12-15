import Foundation
import Testing

/// Follow-up C of 0.7.8's freeze audit (the review of #313): `LanguagePackManager.state(_:)` answers from the state it
/// keeps (`states`), and only where it keeps none for a pack reads the disk (`store.installed(pack)`: the pack's
/// install.json), on the main thread, where Settings, the input menu and each key's usable languages ask it. `remove(_:)`
/// set the removed pack's state to nil, so every `state(_:)` of it after a removal read install.json again, though the
/// manager knows the pack isn't installed. After a removal the state must be kept as not installed. Read from the input
/// method's sources (its app target can't be linked into a test), as AuditCLanguagePackSizeTests reads them.
struct FollowupCLanguagePackStateTests {
    /// What `remove(_:)` sets the pack's state to, on removal or failure: never nil (the disk read on every call after
    /// it), and `.notInstalled` once the pack is removed.
    @Test func aRemovedPacksStateIsKeptNotReadFromDisk() throws {
        let packs = try AuditCSource.code("Sources/AllInOneIME/LanguagePacks.swift")
        let remove = try AuditCSource.block(packs, "func remove(_ pack: LanguagePack)")
        let given = Self.statesGiven(in: remove)
        #expect(!given.isEmpty, "remove(_:) sets no state for the pack")
        #expect(!given.contains("nil"), """
            remove(_:) sets the pack's state to nil: each state(_:) after it reads the pack's install.json on the main \
            thread (states set: \(given))
            """)
        #expect(given.contains { $0 == ".notInstalled" || $0.hasSuffix("State.notInstalled") },
                "the removed pack's state isn't kept as .notInstalled (states set: \(given))")
        #expect(!remove.contains("states.removeValue"), "remove(_:) drops the pack's state: \(remove)")
    }

    /// What `code` sets `states[pack.id]` to, trimmed: `states[pack.id] = value`, or its place in a tuple's assignment
    /// (`(states[pack.id], sizes[pack.id]) = (value, nil)`).
    static func statesGiven(in code: String) -> [String] {
        let target = ["states[pack.id]", "self.states[pack.id]"]
        var given: [String] = []
        for line in code.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where line.contains("states[pack.id]") {
            if line.hasPrefix("("), let equals = line.range(of: ") = (") {
                let names = Self.elements(String(line[line.index(after: line.startIndex)..<equals.lowerBound]))
                let rest = line[equals.upperBound...]
                let values = Self.elements(String(rest[..<(rest.lastIndex(of: ")") ?? rest.endIndex)]))
                if let place = names.firstIndex(where: target.contains), values.indices.contains(place) { given.append(values[place]) }
            } else if let name = target.reversed().compactMap({ line.range(of: $0 + " = ") }).first, name.lowerBound == line.startIndex {
                given.append(String(line[name.upperBound...]).trimmingCharacters(in: .whitespaces))
            }
        }
        return given
    }

    /// `list`'s comma-separated elements, trimmed: commas within brackets or a string literal don't separate.
    static func elements(_ list: String) -> [String] {
        var elements: [String] = [], current = "", depth = 0, quoted = false
        for character in list {
            if character == "\"" { quoted.toggle() }
            if !quoted, "([{".contains(character) { depth += 1 }
            if !quoted, ")]}".contains(character) { depth -= 1 }
            if character == ",", depth == 0, !quoted {
                elements.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(character)
            }
        }
        elements.append(current.trimmingCharacters(in: .whitespaces))
        return elements
    }
}
