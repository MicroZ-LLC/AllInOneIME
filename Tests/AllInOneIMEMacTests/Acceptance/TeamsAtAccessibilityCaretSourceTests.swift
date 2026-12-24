import Foundation
import Testing

@Suite
struct TeamsAtAccessibilityCaretSourceTests {
    static let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/AllInOneIME")

    static func read(_ name: String) throws -> String {
        try String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8)
    }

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

    static func allSources() throws -> [(name: String, text: String)] {
        let names = try FileManager.default.contentsOfDirectory(atPath: sources.path).filter { $0.hasSuffix(".swift") }.sorted()
        return try names.map { ($0, try read($0)) }
    }

    static func readCaretOffsetFunction() throws -> (file: String, text: String, body: String) {
        var found: [(file: String, text: String, body: String)] = []
        for (name, text) in try allSources() {
            for mark in text.ranges(of: "func ") {
                let function = text[mark.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }
                guard function.contains("readCaretOffset"), let body = balanced(in: text, from: mark.upperBound) else { continue }
                found.append((name, text, try withItsHelper(body, in: text)))
            }
        }
        try #require(found.count == 1, "exactly one function whose name contains readCaretOffset is needed: \(found.map(\.file))")
        return found[0]
    }

    private static func withItsHelper(_ body: String, in text: String) throws -> String {
        guard let call = body.firstMatch(of: #/Self\.(\w+) \{/#), let mark = text.range(of: "func \(call.output.1)(") else { return body }
        let helper = try #require(balanced(in: text, from: mark.upperBound), "\(call.output.1) has no body")
        let reads = helper.ranges(of: "read()")
        try #require(reads.count == 1, "\(call.output.1) must run what it is given in one place: \(helper)")
        return body.replacingCharacters(in: call.range, with: helper[..<reads[0].lowerBound])
    }

    private static func caretOffsetFunctions() throws -> String {
        let text = try read("FocusedField.swift")
        let bodies = text.ranges(of: "func ").compactMap { mark -> String? in
            let name = text[mark.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            return name.lowercased().contains("caretoffset") ? balanced(in: text, from: mark.upperBound) : nil
        }
        try #require(!bodies.isEmpty, "FocusedField.swift needs a function whose name contains CaretOffset (accessibilityCaretOffset)")
        return bodies.joined(separator: "\n")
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
        let body = try Self.caretOffsetFunctions()
        #expect(body.contains("kAXSelectedTextRangeAttribute"), "it must read the selected range: \(body)")
        #expect(body.contains("location"), "it must return the range's location: \(body)")
        for forbidden in ["kAXValueAttribute", "kAXNumberOfCharactersAttribute"] {
            #expect(!body.contains(forbidden), "the value's length is the placeholder's in an empty box, not the caret: \(forbidden)")
        }
        #expect(body.contains("element(in:") && !body.contains("systemWideElement"),
                "it must go through the focused application's element by pid (refuses our own process): \(body)")
    }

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

    @Test func theReadWaitsForTheKeyToBeDoneAtLeastATenthOfASecond() throws {
        let body = try Self.readCaretOffsetFunction().body
        let later = try Self.deferral(in: body)
        #expect(later.seconds >= 0.1, "the read must come at least 0.1 s after the key (Teams' Accessibility needs ~0.1 s), not \(later.seconds)")
        #expect(later.queue == "global", "the read is scheduled on a global (background) queue, not DispatchQueue.\(later.queue)")
        let call = try #require(body.range(of: "FocusedField.accessibilityCaretOffset"), "the read lives in FocusedField.accessibilityCaretOffset")
        #expect(later.range.lowerBound < call.lowerBound, "the read must run inside the deferred block, after the asyncAfter: \(body)")
        #expect(!body.contains("DispatchQueue.main.sync"), "nothing may wait on the main thread: \(body)")
    }

    @Test func secureInputIsCheckedAgainOnTheBackgroundThreadBeforeTheRead() throws {
        let body = try Self.readCaretOffsetFunction().body
        let later = try Self.deferral(in: body)
        let call = try #require(body.range(of: "FocusedField.accessibilityCaretOffset"), "the read lives in FocusedField.accessibilityCaretOffset")
        try #require(later.range.upperBound <= call.lowerBound, "the read must be inside the deferred block: \(body)")
        #expect(body[later.range.upperBound..<call.lowerBound].contains("SecureInput.isOn"),
                "secure input must be asked again between the queue hop and the read (as TextBeforeCaret.read does): \(body)")
    }

    @Test func aPasswordFieldIsAnsweredNilBeforeTheRangeIsRead() throws {
        let body = try Self.caretOffsetFunctions()
        let subrole = try #require(body.range(of: "kAXSubroleAttribute"), "it must read the element's subrole to refuse a password field: \(body)")
        #expect(body.contains("kAXSecureTextFieldSubrole"), "it must compare the subrole to kAXSecureTextFieldSubrole: \(body)")
        let range = try #require(body.range(of: "kAXSelectedTextRangeAttribute"), "it must read the selected range: \(body)")
        #expect(subrole.lowerBound < range.lowerBound, "the subrole must be checked before the range (the number of a password field is never read): \(body)")
        #expect(body.contains("element(in:"), "it still goes through the focused application's element by pid: \(body)")
    }
}
