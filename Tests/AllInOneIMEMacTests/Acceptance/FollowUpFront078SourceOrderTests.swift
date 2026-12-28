import Foundation
import Testing

enum FollowUpFront078Source {
    struct Function {
        var name: String
        var file: String
        var whole: String
        var body: String
    }

    static let executable = "Sources/AllInOneIME"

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

    static func executableFiles(containing needle: String) throws -> [String] {
        let folder = AuditCSource.root.appendingPathComponent(executable)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }.sorted()
        return try names.map { "\(executable)/\($0)" }.filter { try AuditCSource.code($0).contains(needle) }
    }

    static func calls(_ name: String, in body: String) -> Bool {
        body.range(of: #"\b\#(name)\s*\("#, options: .regularExpression) != nil
    }

    static func first(of needles: [String], calling names: [String] = [], in body: String, from: String.Index) -> String.Index? {
        let found = needles.compactMap { body.range(of: $0, range: from..<body.endIndex)?.lowerBound }
            + names.compactMap { body.range(of: #"\b\#($0)\s*\("#, options: .regularExpression, range: from..<body.endIndex)?.lowerBound }
        return found.min()
    }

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

    @Test func yourNameIsSavedOnReturnAndOnLosingTheFocus() throws {
        let code = try AuditCSource.code("\(Source.executable)/PrivacySettings.swift")
        for position in AuditCSource.positions(of: ".onChange(of: model.config.yourName)", in: code) {
            let handler = try #require(Source.block(code, from: position), "an onChange without a block")
            #expect(!handler.contains("save("), "saved on every keystroke: \(handler)")
        }
        let label = try #require(code.range(of: "\"Your name\""), "no \"Your name\" field")
        let field = try #require(code[..<label.lowerBound].range(of: "BlockField(", options: .backwards), "no field for the name")
        let blocks = try AuditCSource.code("\(Source.executable)/SettingsBlockForm.swift")
        let block = try #require(blocks.range(of: "struct BlockField"), "no BlockField")
        #expect(Source.block(blocks, from: block.upperBound)?.contains("TextField(") == true, "BlockField isn't a text field")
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
