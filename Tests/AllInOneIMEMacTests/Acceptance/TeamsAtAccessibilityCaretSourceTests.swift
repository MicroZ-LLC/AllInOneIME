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
//
// Loop C (DESIGN.md P3 and the reviewer's minor points; written by the test author of that loop). The handler (the one function
// whose name contains `readCaretOffset`) must not race the key that asked, must re-check secure input where it reads, and must
// never read or log a password field's offset (rule 4: no password length is logged). The exact shape these tests read:
//  5. Off the key: the body has `DispatchQueue.global(...).asyncAfter(deadline: .now() + <seconds>` with seconds >= 0.1 (a
//     number literal; the probe saw Teams' Accessibility right ~0.1 s after a key), the receiver being a global queue (never
//     `DispatchQueue.main`), the `asyncAfter` before the `FocusedField.accessibilityCaretOffset` call (the call runs inside it),
//     and no `DispatchQueue.main.sync`. A `DispatchQueue.main.async` hop before it (the key is done) is the plan, not tested.
//  6. Secure input is asked again on the background thread, after the queue hop and before the read: the text between that
//     `asyncAfter` and `FocusedField.accessibilityCaretOffset` contains `SecureInput.isOn` (the check TextBeforeCaret.read
//     makes at the same place), answering nil where it is on.
//  7. A password field is answered nil, its number never read: `FocusedField.accessibilityCaretOffset` itself refuses an
//     AXSecureTextField: its body reads `kAXSubroleAttribute` and compares to `kAXSecureTextFieldSubrole` BEFORE it reads
//     `kAXSelectedTextRangeAttribute`, and still goes through `element(in:` (test 4). (FocusedField.isSecure is the same
//     check as `readPasswordField` makes; the handler need not call it.) The handler logs only what that function returns.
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

    // MARK: - Loop C

    /// The seconds of the first `.asyncAfter(deadline: .now() + <number>` in `body` that has a number there, the range of the
    /// call, and the receiver's name after the last `DispatchQueue.` before it.
    private static func deferral(in body: String) throws -> (seconds: Double, range: Range<String.Index>, queue: Substring) {
        let call = try #require(body.range(of: ".asyncAfter(deadline: .now() +"),
                                "the read must be scheduled with asyncAfter(deadline: .now() + <seconds>) so it runs after the key: \(body)")
        let number = body[call.upperBound...].drop { $0 == " " }.prefix { $0.isNumber || $0 == "." }
        let seconds = try #require(Double(String(number)), "a number literal after .now() + is needed: \(body[call.upperBound...].prefix(40))")
        let before = body[..<call.lowerBound]
        let queue = try #require(before.ranges(of: "DispatchQueue.").last.map { before[$0.upperBound...].prefix { $0.isLetter } },
                                 "the receiver must be a DispatchQueue: \(before.suffix(60))")
        return (seconds, call, queue)
    }

    /// P3 (a): the read is scheduled on a global queue at least 0.1 s ahead, the read inside it, nothing waits on the main thread.
    @Test func theReadWaitsForTheKeyToBeDoneAtLeastATenthOfASecond() throws {
        let body = try Self.readCaretOffsetFunction().body
        let later = try Self.deferral(in: body)
        #expect(later.seconds >= 0.1, "the read must come at least 0.1 s after the key (Teams' Accessibility needs ~0.1 s), not \(later.seconds)")
        #expect(later.queue == "global", "the read is scheduled on a global (background) queue, not DispatchQueue.\(later.queue)")
        let call = try #require(body.range(of: "FocusedField.accessibilityCaretOffset"), "the read lives in FocusedField.accessibilityCaretOffset")
        #expect(later.range.lowerBound < call.lowerBound, "the read must run inside the deferred block, after the asyncAfter: \(body)")
        #expect(!body.contains("DispatchQueue.main.sync"), "nothing may wait on the main thread: \(body)")
    }

    /// P3 (b): secure input is checked again on the background thread, after the hop and before the read.
    @Test func secureInputIsCheckedAgainOnTheBackgroundThreadBeforeTheRead() throws {
        let body = try Self.readCaretOffsetFunction().body
        let later = try Self.deferral(in: body)
        let call = try #require(body.range(of: "FocusedField.accessibilityCaretOffset"), "the read lives in FocusedField.accessibilityCaretOffset")
        try #require(later.range.upperBound <= call.lowerBound, "the read must be inside the deferred block: \(body)")
        #expect(body[later.range.upperBound..<call.lowerBound].contains("SecureInput.isOn"),
                "secure input must be asked again between the queue hop and the read (as TextBeforeCaret.read does): \(body)")
    }

    /// P3 (c): a password field's offset is never read: the reader refuses an AXSecureTextField before it asks for the range.
    @Test func aPasswordFieldIsAnsweredNilBeforeTheRangeIsRead() throws {
        let text = try Self.read("FocusedField.swift")
        var function: String?
        for mark in text.ranges(of: "func ") {
            let name = text[mark.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            if name.lowercased().contains("caretoffset") { function = Self.balanced(in: text, from: mark.upperBound) }
        }
        let body = try #require(function, "FocusedField.swift needs a function whose name contains CaretOffset (accessibilityCaretOffset)")
        let subrole = try #require(body.range(of: "kAXSubroleAttribute"), "it must read the element's subrole to refuse a password field: \(body)")
        #expect(body.contains("kAXSecureTextFieldSubrole"), "it must compare the subrole to kAXSecureTextFieldSubrole: \(body)")
        let range = try #require(body.range(of: "kAXSelectedTextRangeAttribute"), "it must read the selected range: \(body)")
        #expect(subrole.lowerBound < range.lowerBound, "the subrole must be checked before the range (the number of a password field is never read): \(body)")
        #expect(body.contains("element(in:"), "it still goes through the focused application's element by pid: \(body)")
    }
}
