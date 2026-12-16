import Foundation
import Testing

// Follow-up of the front context review, 0.7.8 (owner decisions, 2026-12-15), items F4 (the Mac's part), F5 (a) and F6,
// written from the findings' text by a separate agent (AGENTS.md rules 11 and 20). What they ask lives in the input
// method's executable target (Accessibility, SwiftUI), which a test can't load: its sources are read without comments
// (`AuditCSource`, as PageSnapshotPrivacyTests does) and the order of their calls checked.
//  F4. The selection read after the "@" key (Sources/AllInOneIME/SelectedText.swift, `readSelectionAfterKey` and what it
//      calls), in a Chromium browser: wakes the page (`PageContextReader.wake(`), waits for the built focus
//      (`builtFocus(`), confirms it is no password field (`passwordState(` … false, `isNoPassword(`, or
//      `checkedFocus(`, which does) before the selected text (`kAXSelectedTextAttribute`) is read, and lets the page go
//      (`PageContextReader.release(`). Where the read is: a function that wakes the page and reads the selected text
//      (in its body, or through a function of SelectedText.swift or of its own file), reached from
//      `readSelectionAfterKey` through SelectedText.swift's functions.
//  F5 (a). Settings → Privacy's "Your name" (Sources/AllInOneIME/PrivacySettings.swift) is saved on Return and when it
//      loses the focus, as the words-to-hide field: `.onSubmit`, a `@FocusState` the field is `.focused` with and whose
//      change is acted on; never on every keystroke (no `.onChange(of: model.config.yourName)` that saves).
//  F6. FrontContextReader.read(app:pid:pointer:) (Sources/AllInOneIME/FrontContextReader.swift): once the window's own
//      text was read as the fallback (`FrontWindowReader(…).read(application)`), the focus and secure input are checked
//      again (`checkedFocus(application, expected: focused)`, tried: a refusal thrown) before the context is returned.

/// The functions of the input method's sources, read without comments (`AuditCSource.code`).
enum FollowUpFront078Source {
    struct Function {
        var name: String
        var file: String
        /// From `func` to its closing brace.
        var whole: String
        /// Its body: from its opening brace on.
        var body: String
    }

    static let executable = "Sources/AllInOneIME"

    /// The functions in `file` (from the repository's root): each `func` with its block (one whose braces don't close is
    /// left out).
    static func functions(in file: String) throws -> [Function] {
        let code = try AuditCSource.code(file)
        let regex = try NSRegularExpression(pattern: #"\bfunc\s+([A-Za-z_][A-Za-z0-9_]*)"#)
        let matches = regex.matches(in: code, range: NSRange(code.startIndex..., in: code))
        return matches.compactMap { match -> Function? in
            guard let start = Range(match.range, in: code)?.lowerBound, let name = Range(match.range(at: 1), in: code),
                  let whole = block(code, from: start), let open = whole.firstIndex(of: "{") else { return nil }
            return Function(name: String(code[name]), file: file, whole: whole, body: String(whole[open...]))
        }
    }

    /// `code` from `begin` to the brace closing the first block opened after it; nil where none closes.
    static func block(_ code: String, from begin: String.Index) -> String? {
        guard let open = code[begin...].firstIndex(of: "{") else { return nil }
        var depth = 0
        var index = open
        while index < code.endIndex {
            if code[index] == "{" { depth += 1 }
            if code[index] == "}" {
                depth -= 1
                if depth == 0 { return String(code[begin...index]) }
            }
            index = code.index(after: index)
        }
        return nil
    }

    /// The executable's files (from the repository's root) whose code has `needle`.
    static func executableFiles(containing needle: String) throws -> [String] {
        let folder = AuditCSource.root.appendingPathComponent(executable)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }.sorted()
        return try names.map { "\(executable)/\($0)" }.filter { try AuditCSource.code($0).contains(needle) }
    }

    /// Whether `body` calls a function named `name`.
    static func calls(_ name: String, in body: String) -> Bool {
        body.range(of: #"\b\#(name)\s*\("#, options: .regularExpression) != nil
    }

    /// Where `body` first calls one of `names`, or has one of `needles`, at or after `from`.
    static func first(of needles: [String], calling names: [String] = [], in body: String, from: String.Index) -> String.Index? {
        let found = needles.compactMap { body.range(of: $0, range: from..<body.endIndex)?.lowerBound }
            + names.compactMap { body.range(of: #"\b\#($0)\s*\("#, options: .regularExpression, range: from..<body.endIndex)?.lowerBound }
        return found.min()
    }

    /// `start` and the functions among `among` it reaches by name, `depth` calls deep.
    static func reached(from start: Function, among: [Function], depth: Int) -> [Function] {
        var reached = [start], frontier = [start]
        for _ in 0..<depth {
            let next = among.filter { candidate in
                !reached.contains { $0.name == candidate.name && $0.file == candidate.file }
                    && frontier.contains { calls(candidate.name, in: $0.body) }
            }
            reached += next
            frontier = next
        }
        return reached
    }
}

struct FollowUpFront078SourceOrderTests {
    typealias Source = FollowUpFront078Source

    // MARK: - F4. The selection read after the key, in a Chromium browser

    /// The selection read after the key: in a function that wakes the page and reads the selected text, reached from
    /// `readSelectionAfterKey`, the page woken, the built focus waited for, its password check, then the selected text
    /// read; the page let go.
    @Test func theSelectionReadAfterTheKeyWakesThePageAndChecksTheFieldFirst() throws {
        let selectedText = try Source.functions(in: "\(Source.executable)/SelectedText.swift")
        let entry = try #require(selectedText.first { $0.name == "readSelectionAfterKey" }, "no readSelectionAfterKey")
        let reachable = Source.reached(from: entry, among: selectedText, depth: 3)
        let homes = try Source.executableFiles(containing: "PageContextReader.wake(")
        var targets: [(function: Source.Function, readers: [String])] = []
        for file in Set(homes + ["\(Source.executable)/SelectedText.swift"]).sorted() {
            let functions = file.hasSuffix("/SelectedText.swift") ? selectedText : try Source.functions(in: file)
            let local = Set((selectedText + functions).filter { $0.body.contains("kAXSelectedTextAttribute") }.map(\.name))
            for function in functions where function.body.contains("PageContextReader.wake(") {
                let readers = local.filter { $0 != function.name && Source.calls($0, in: function.body) }.sorted()
                let called = reachable.contains { $0.name == function.name || Source.calls(function.name, in: $0.body) }
                if called, function.body.contains("kAXSelectedTextAttribute") || !readers.isEmpty { targets.append((function, readers)) }
            }
        }
        let none = "the selection read after the key never wakes the page (no function reached from readSelectionAfterKey both "
            + "wakes it and reads kAXSelectedTextAttribute)"
        let target = try #require(targets.first, "\(none)")
        let body = target.function.body
        let wake = try #require(body.range(of: "PageContextReader.wake("), "\(target.function.name): no wake")
        let built = try #require(Source.first(of: ["builtFocus("], in: body, from: wake.upperBound),
                                 "\(target.function.name): no built focus waited for after the wake")
        let checked = try #require(Source.first(of: ["passwordState(", "isNoPassword(", "checkedFocus("], in: body, from: built),
                                   "\(target.function.name): no password check of the built focus")
        let read = Source.first(of: ["kAXSelectedTextAttribute"], calling: target.readers, in: body, from: checked)
        #expect(read != nil, "\(target.function.name): the selected text isn't read after the password check")
        let early = Source.first(of: ["kAXSelectedTextAttribute"], calling: target.readers, in: body, from: body.startIndex)
        #expect(early.map { $0 > checked } ?? false, "\(target.function.name): the selected text is read before the password check")
        #expect(body.contains("PageContextReader.release("), "\(target.function.name): the page is never let go")
    }

    // MARK: - F5 (a). "Your name" saved on Return and on losing the focus

    @Test func yourNameIsSavedOnReturnAndOnLosingTheFocus() throws {
        let code = try AuditCSource.code("\(Source.executable)/PrivacySettings.swift")
        for position in AuditCSource.positions(of: ".onChange(of: model.config.yourName)", in: code) {
            let handler = try #require(Source.block(code, from: position), "an onChange without a block")
            #expect(!handler.contains("save("), "saved on every keystroke: \(handler)")
        }
        let label = try #require(code.range(of: "\"Your name\""), "no \"Your name\" field")
        let field = try #require(code[..<label.lowerBound].range(of: "TextField(", options: .backwards), "no TextField for the name")
        let end = code.range(of: "Toggle(", range: field.upperBound..<code.endIndex)?.lowerBound ?? code.endIndex
        let modifiers = String(code[field.lowerBound..<end])
        #expect(modifiers.range(of: #"\.onSubmit\s*[({]"#, options: .regularExpression) != nil, "the name isn't saved on Return: \(modifiers)")
        let focusedPattern = #"\.focused\(\$(\w+)"#
        let focus = try #require(modifiers.range(of: focusedPattern, options: .regularExpression), "the name field has no focus state: \(modifiers)")
        let name = String(modifiers[focus].dropFirst(".focused($".count))
        #expect(name != "wordsFocused", "the name field shares the words field's focus")
        #expect(code.range(of: #"@FocusState\s+(private\s+)?var\s+\#(name)\b"#, options: .regularExpression) != nil,
                "\(name) isn't a @FocusState")
        #expect(code.range(of: #"\.onChange\(of:\s*\#(name)\b"#, options: .regularExpression) != nil,
                "nothing happens when the name field loses the focus (\(name))")
    }

    // MARK: - F6. The focus checked again after the window's own text was read

    @Test func theFocusIsCheckedAgainAfterTheWindowsFallbackRead() throws {
        let code = try AuditCSource.code("\(Source.executable)/FrontContextReader.swift")
        let read = try AuditCSource.block(code, "static func read(app: String, pid: pid_t, pointer: CGPoint)")
        let walk = try #require(read.range(of: "FrontWindowReader("), "no fallback walk")
        let returned = try #require(read.range(of: "return context", options: .backwards), "no context returned")
        try #require(walk.upperBound < returned.lowerBound, "the context returned before the walk")
        let after = String(read[walk.upperBound..<returned.lowerBound])
        let check = #"checkedFocus\(\s*application,\s*expected:\s*focused\b"#
        #expect(after.range(of: check, options: .regularExpression) != nil,
                "the focus isn't checked again after the window's own text was read: \(after)")
        let tried = after.range(of: #"try\s+(PageContextReader\.)?"# + check, options: .regularExpression) != nil
        #expect(tried || after.contains("throw "), "a refusal of that check isn't thrown: \(after)")
    }
}
