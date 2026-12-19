import Foundation
import Testing

// The Mac side of the Teams magic-key fix (0.7.9, "teams-at-ax"): written from the spec by an author other than the
// implementer's (AGENTS.md rule 11); the implementer never edits this file. Source-read test (nothing is run: the read
// asks the live Accessibility tree, which a test must not touch), as the other source-reading acceptance tests here.
//
// The spec (DESIGN.md, item 1): no key waits for Accessibility. The core no longer has the synchronous hook
// `SessionServices.caretOffsetFromAccessibility`; it asks `SessionOutput.readCaretOffset(id:focus:)` off the key's path
// and the shell answers `SessionEvent.caretOffset(Int?, id:focus:)`: the number of characters before the caret in the field
// that has the focus, as the host's own Accessibility tells it (the focused element's selected range location), for a web
// view host only (Microsoft Teams: the same predicate as `staleAfterBackspace`), never read on the main thread (a quarter of
// a second at most per call), and handed back to the session on the main thread, as `readBeforeRun` does.
//
// What the implementer must provide (the exact shape these tests read; names beyond these are free):
//  1. No file under Sources/AllInOneIME mentions `caretOffsetFromAccessibility` (SessionServices+Mac.swift sets no hook).
//  2. Sources/AllInOneIME/InputController.swift has a case for `.readCaretOffset(` in its output switch (next to
//     `.readBeforeRun`).
//  3. Exactly one function whose name is or contains `readCaretOffset` is declared (`func readCaretOffset...`) in some file
//     under Sources/AllInOneIME (TextBeforeCaret.swift's neighbour in a small file of its own is the plan, but any file
//     does). Its body (braces balanced, nested closures included) is:
//       a. limited to web view hosts: it contains `AllInOneIMEInputController.chromiumApps.isWebViewHost`;
//       b. it calls `FocusedField.accessibilityCaretOffset` (the read lives there, `element(in:)`: never our own process,
//          0.25 s messaging timeout);
//       c. off the main thread: a `DispatchQueue.global` (or `Task.detached`) appears before that call in the body, and the
//          body never has `DispatchQueue.main.sync`;
//       d. it hands `.caretOffset(` back to the session on the main thread: `DispatchQueue.main` appears after the call
//          and `.caretOffset(` appears in the body (the answer carries `id` and `focus`);
//       e. the log line keeps its content, "accessibility caret <n|nil> in a stale host (<ms> ms)" (the file that declares
//          the function contains `accessibility caret`), counts only.
//  4. FocusedField's reader is as before: a function whose name contains `CaretOffset` (`accessibilityCaretOffset(in:)`;
//     the match ignores case) reads the selected range's location, no value length, through `element(in:`.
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

    /// Every Swift file under Sources/AllInOneIME: its name and text.
    static func allSources() throws -> [(name: String, text: String)] {
        let names = try FileManager.default.contentsOfDirectory(atPath: sources.path).filter { $0.hasSuffix(".swift") }.sorted()
        return try names.map { ($0, try read($0)) }
    }

    /// The file and body of the one function whose name contains `readCaretOffset`.
    static func readCaretOffsetFunction() throws -> (file: String, text: String, body: String) {
        var found: [(file: String, text: String, body: String)] = []
        for (name, text) in try allSources() {
            for mark in text.ranges(of: "func ") {
                let function = text[mark.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }
                guard function.contains("readCaretOffset"), let body = balanced(in: text, from: mark.upperBound) else { continue }
                found.append((name, text, body))
            }
        }
        try #require(found.count == 1, "exactly one function whose name contains readCaretOffset is needed: \(found.map(\.file))")
        return found[0]
    }

    @Test func theSynchronousHookIsGone() throws {
        for (name, text) in try Self.allSources() {
            #expect(!text.contains("caretOffsetFromAccessibility"), "\(name) still uses the synchronous hook the core no longer has")
        }
    }

    @Test func theShellAnswersTheReadOffTheKeyPath() throws {
        let controller = try Self.read("InputController.swift")
        #expect(controller.contains(".readCaretOffset("), "InputController's output switch must handle .readCaretOffset")
    }

    @Test func theReadIsForWebViewHostsOnly() throws {
        let function = try Self.readCaretOffsetFunction()
        #expect(function.body.contains("AllInOneIMEInputController.chromiumApps.isWebViewHost"),
                "the read must be limited to web view hosts, as staleAfterBackspace is: \(function.body)")
        #expect(function.text.contains("accessibility caret"), "the log line keeps its content (counts only): \(function.file)")
    }

    @Test func theReadIsMadeOffTheMainThreadAndHandedBackOnIt() throws {
        let function = try Self.readCaretOffsetFunction()
        let body = function.body
        #expect(!body.contains("DispatchQueue.main.sync"), "a read must never wait on the main thread: \(body)")
        let call = try #require(body.range(of: "FocusedField.accessibilityCaretOffset"),
                                "the read lives in FocusedField.accessibilityCaretOffset: \(body)")
        let background = body.range(of: "DispatchQueue.global") ?? body.range(of: "Task.detached")
        let off = try #require(background, "the read must run on a background queue: \(body)")
        #expect(off.lowerBound < call.lowerBound, "the background queue must come before the call, the call inside it: \(body)")
        #expect(body.contains(".caretOffset("), "the answer is handed back as SessionEvent.caretOffset: \(body)")
        #expect(body[call.upperBound...].contains("DispatchQueue.main"), "the answer goes back on the main thread: \(body)")
    }

    @Test func theReadTakesTheSelectedRangeLocationNotTheValueLength() throws {
        let text = try Self.read("FocusedField.swift")
        var function: String?
        for mark in text.ranges(of: "func ") {
            let name = text[mark.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            if name.lowercased().contains("caretoffset") { function = Self.balanced(in: text, from: mark.upperBound) }
        }
        let body = try #require(function, "FocusedField.swift needs a function whose name contains CaretOffset (accessibilityCaretOffset)")
        #expect(body.contains("kAXSelectedTextRangeAttribute"), "it must read the selected range: \(body)")
        #expect(body.contains("location"), "it must return the range's location: \(body)")
        for forbidden in ["kAXValueAttribute", "kAXNumberOfCharactersAttribute"] {
            #expect(!body.contains(forbidden), "the value's length is the placeholder's in an empty box, not the caret: \(forbidden)")
        }
        #expect(body.contains("element(in:") && !body.contains("systemWideElement"),
                "it must go through the focused application's element by pid (refuses our own process): \(body)")
    }
}
