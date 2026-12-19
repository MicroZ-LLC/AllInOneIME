import Foundation
import Testing

// The Mac side of the Teams magic-key fix (0.7.9, "teams-at-ax"): written from the spec by an author other than the
// implementer's (AGENTS.md rule 11); the implementer never edits this file. Source-read test (nothing is run: the hook
// reads the live Accessibility tree, which a test must not touch), as the other source-reading acceptance tests here.
//
// The spec: Core's `SessionServices.caretOffsetFromAccessibility: (String?) -> Int?` (app id -> characters before the
// caret as the host's Accessibility tells, nil unknown) is set by the app for web view hosts only, with the same predicate
// as `staleAfterBackspace`, and it reads the focused element's `kAXSelectedTextRangeAttribute` location, never the length
// of the value (Teams's compose box value is the placeholder "Type a message\n", 15 characters, when it is empty).
//
// What the implementer must provide (the exact shape these tests read):
//  1. Sources/AllInOneIME/SessionServices+Mac.swift has ONE statement `services.caretOffsetFromAccessibility = { ... }`
//     (the closure ends where braces balance). Its body contains `AllInOneIMEInputController.chromiumApps.isWebViewHost`,
//     so the answer for any other host is nil (a bare `{ app in FocusedField.x(app) }` with no predicate fails), and it
//     calls `FocusedField.` (the read lives there).
//  2. Sources/AllInOneIME/FocusedField.swift has a function whose name contains `caretOffset` (for example
//     `static func accessibilityCaretOffset(in app: String?) -> Int?`). Its body (braces balanced) contains
//     `kAXSelectedTextRangeAttribute` and `location`, and none of `kAXValueAttribute`, `kAXNumberOfCharactersAttribute`
//     (no value length). It may call `element(in:...)`, which refuses our own process (checked: see 3).
//  3. The same function body goes through `FocusedField.element` / `element(in:` (the focused application's element by pid,
//     which refuses our own process) and does not read `systemWideElement`'s focus itself.
@Suite
struct TeamsAtAccessibilityCaretSourceTests {
    static let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/AllInOneIME")

    static func read(_ name: String) throws -> String {
        try String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8)
    }

    /// The text from the first `{` at or after `start` to its matching `}`.
    static func balanced(in text: String, from start: String.Index) -> String? {
        guard let open = text[start...].firstIndex(of: "{") else { return nil }
        var depth = 0
        var index = open
        while index < text.endIndex {
            if text[index] == "{" { depth += 1 }
            if text[index] == "}" { depth -= 1; if depth == 0 { return String(text[open...index]) } }
            index = text.index(after: index)
        }
        return nil
    }

    @Test func theHookIsSetForWebViewHostsOnly() throws {
        let text = try Self.read("SessionServices+Mac.swift")
        let marks = text.ranges(of: "services.caretOffsetFromAccessibility =")
        try #require(marks.count == 1, "SessionServices+Mac.swift must set services.caretOffsetFromAccessibility exactly once")
        let body = try #require(Self.balanced(in: text, from: marks[0].upperBound), "the closure is not balanced")
        #expect(body.contains("AllInOneIMEInputController.chromiumApps.isWebViewHost"),
                "the hook must be limited to web view hosts, as staleAfterBackspace is: \(body)")
        #expect(body.contains("FocusedField."), "the read lives in FocusedField: \(body)")
    }

    @Test func theReadTakesTheSelectedRangeLocationNotTheValueLength() throws {
        let text = try Self.read("FocusedField.swift")
        var function: String?
        for mark in text.ranges(of: "func ") {
            let name = text[mark.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            if name.lowercased().contains("caretoffset") { function = Self.balanced(in: text, from: mark.upperBound) }
        }
        let body = try #require(function, "FocusedField.swift needs a function whose name contains caretOffset")
        #expect(body.contains("kAXSelectedTextRangeAttribute"), "it must read the selected range: \(body)")
        #expect(body.contains("location"), "it must return the range's location: \(body)")
        for forbidden in ["kAXValueAttribute", "kAXNumberOfCharactersAttribute"] {
            #expect(!body.contains(forbidden), "the value's length is the placeholder's in an empty box, not the caret: \(forbidden)")
        }
        #expect(body.contains("element(in:") && !body.contains("systemWideElement"),
                "it must go through the focused application's element by pid (refuses our own process): \(body)")
    }
}
