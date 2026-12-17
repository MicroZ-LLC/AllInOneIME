import AllInOneIMECore
@testable import AllInOneIMEMac
import Foundation
import Testing

// Acceptance tests for 0.7.9's addendum (2026-12-17, after the on-screen tests in Teams), the Mac half of R6 and R8,
// written from the spec by a separate agent (AGENTS.md rule 11): the implementer never edits this file; if a test looks
// wrong, say so in the PR.
//
// R6. The session asks the shell for the window where the field's password state could not be told and the shell says
//     its read of the window wakes the app's tree and tells the focused element itself (`SessionServices.wakesTree`).
//     On the Mac that service answers yes for an Electron app whose tree is woken, as before, and for a web view host;
//     no for every other app. The Mac sets it in the input method's executable target (SessionServices+Mac.swift),
//     which a test can't load: what it asks is read from its source without comments (`AuditCSource`, as
//     WebViewApps079SourceTests does), and what those it asks answer for each kind of app is asked of the library
//     (`ChromiumApps.Known`, `FieldInfo`) over the made-up bundles of WebViewApps079AcceptanceTests.
// R8. The Mac shell logs, at debug level only, where the caret is and what kind of character is before it (its Unicode
//     general category, whether it is a line break or a blank), never the character itself: the log's words for a
//     character (`FieldReading.kind(of:)`) asked for characters of each kind, and the lines the read of what is before
//     the caret logs (`FieldReading.beforeCaret(in:)`) read from the source.

struct WebViewApps079WakesTreeTests {
    typealias Source = FollowUpFront078Source

    static let file = "\(Source.executable)/SessionServices+Mac.swift"
    /// Names that would make the service say yes for more than an Electron app and a web view host: a Chromium browser
    /// (the session asks `FieldInfo.chromiumBrowser` for those itself), a CEF app, WeChat, or every Chromium app.
    static let broader = ["wakesWithEnhancedUserInterface", "isBrowser", "isChromium", "chromiumApp", "chromiumBrowser",
                          "hasChromium", "otherApps", "ChromiumBrowsers"]

    /// What the Mac sets `wakesTree` to: from `services.wakesTree =` to the end of its closure (or of its line, where it
    /// is a function named), with the bodies of the executable's functions it calls, two calls deep.
    static func service() throws -> (statement: String, asked: String) {
        let code = try AuditCSource.code(file)
        let start = try #require(code.range(of: "services.wakesTree ="), "\(file) no longer sets services.wakesTree")
        let lineEnd = code[start.upperBound...].firstIndex(of: "\n") ?? code.endIndex
        let statement = code[start.lowerBound..<lineEnd].contains("{")
            ? try AuditCSource.block(code, from: start.lowerBound) : String(code[start.lowerBound..<lineEnd])
        let folder = AuditCSource.root.appendingPathComponent(Source.executable)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }.sorted()
        let functions = try files.flatMap { try Source.functions(in: "\(Source.executable)/\($0)") }
        let entry = Source.Function(name: "services.wakesTree", file: file, whole: statement, body: statement)
        let reached = Source.reached(from: entry, among: functions, depth: 2)
        return (statement, reached.map(\.body).joined(separator: "\n"))
    }

    static func names(_ word: String, in code: some StringProtocol) -> Bool {
        String(code).range(of: #"\b\#(word)\b"#, options: .regularExpression) != nil
    }

    /// The Mac sets the service once, in SessionServices+Mac.swift, and nowhere else in the executable.
    @Test func r6_theServiceIsSetOnceByTheMac() throws {
        let folder = AuditCSource.root.appendingPathComponent(Source.executable)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }.sorted()
        var sets: [String] = []
        for name in files {
            let code = try AuditCSource.code("\(Source.executable)/\(name)")
            let count = (try NSRegularExpression(pattern: #"\.wakesTree\s*=(?!=)"#))
                .numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code))
            sets += Array(repeating: name, count: count)
        }
        #expect(sets == ["SessionServices+Mac.swift"], "services.wakesTree set in \(sets)")
    }

    /// The service asks the rule of an Electron app whose tree is woken, as before (Electron's, and not an app that
    /// tells no field: `FrontContextReader.wakesTree`), and whether the app is a web view host.
    @Test func r6_theServiceAsksTheElectronRuleAndTheWebViewHost() throws {
        let (statement, asked) = try Self.service()
        #expect(Self.names("isWebViewHost", in: asked) || Self.names("hasWebView", in: asked),
                "services.wakesTree doesn't ask whether the app is a web view host: \(statement)")
        #expect(Self.names("isElectron", in: asked) || Self.names("electronApp", in: asked),
                "services.wakesTree no longer asks whether the app is an Electron app: \(statement)")
        #expect(Self.names("tellsNoField", in: asked),
                "services.wakesTree no longer leaves out an app that tells no field, as the Electron wake does: \(statement)")
    }

    /// Nothing it asks would say yes for any other app: no browser's rule, no Chromium app's, not the AXEnhancedUserInterface
    /// wake's rule (which says yes for a browser too).
    @Test func r6_theServiceAsksNothingThatTellsAnyOtherApp() throws {
        let (statement, asked) = try Self.service()
        for word in Self.broader {
            #expect(!Self.names(word, in: asked), "services.wakesTree asks \(word): \(statement)")
        }
    }

    /// What the service asks, app by app: yes for an Electron app (Electron's framework with MSWebView2.framework beside
    /// it too) and for a web view host; no for a Chromium browser, WeChat (by its id and by a bundle with its Mojo), a CEF
    /// app, Zoom, a native app, MSWebView2.framework outside Contents/Frameworks, an app not found, no app.
    @Test func r6_whatTheServiceAsksSaysYesForAnElectronAppAndAWebViewHostOnly() throws {
        let (world, known) = try WebViewApps079AcceptanceTests.everyKind()
        defer { world.remove() }
        func electronWoken(_ id: String?) -> Bool { known.isElectron(id) && !FieldInfo(app: id).tellsNoField }
        for id in ["com.hnc.Discord", "com.tinyspeck.slackmacgap", "com.example.electronwebview"] {
            #expect(electronWoken(id), "\(id), an Electron app, isn't told as one whose tree is woken")
        }
        for id in ["com.microsoft.teams2", "com.example.webview"] {
            #expect(known.isWebViewHost(id), "\(id) isn't told as a web view host")
            #expect(!electronWoken(id), "\(id), a web view host, is told as an Electron app")
        }
        let others: [String?] = WebViewApps079AcceptanceTests.browsers + [
            "com.tencent.xinWeChat", "com.example.mojo", "com.example.cef", "us.zoom.xos", "net.whatsapp.WhatsApp",
            "com.example.resources", "com.example.gone", nil, "",
        ]
        for id in others {
            #expect(!electronWoken(id) && !known.isWebViewHost(id), "\(id ?? "nil") would be told yes")
        }
    }
}

struct WebViewApps079CaretLogTests {
    typealias Source = FollowUpFront078Source

    /// A character of each kind: its general category, by Swift's name and Unicode's two letters, and whether it is a
    /// line break or a blank.
    static let kinds: [(character: String, category: String, code: String, lineBreak: Bool, blank: Bool)] = [
        ("1", "decimalNumber", "Nd", false, false), ("a", "lowercaseLetter", "Ll", false, false),
        ("Z", "uppercaseLetter", "Lu", false, false), ("中", "otherLetter", "Lo", false, false),
        ("@", "otherPunctuation", "Po", false, false), ("-", "dashPunctuation", "Pd", false, false),
        ("😀", "otherSymbol", "So", false, false), ("\u{FFFC}", "otherSymbol", "So", false, false),
        ("\u{200B}", "format", "Cf", false, false), ("\u{0001}", "control", "Cc", false, false),
        (" ", "spaceSeparator", "Zs", false, true), ("\u{3000}", "spaceSeparator", "Zs", false, true),
        ("\u{00A0}", "spaceSeparator", "Zs", false, true), ("\t", "control", "Cc", false, true),
        ("\n", "control", "Cc", true, false), ("\r", "control", "Cc", true, false), ("\r\n", "control", "Cc", true, false),
        ("\u{2028}", "lineSeparator", "Zl", true, false), ("\u{2029}", "paragraphSeparator", "Zp", true, false),
    ]

    /// Characters of one kind each (the same category, as much a line break or a blank): the log tells them alike.
    static let alike: [[String]] = [
        ["a", "q", "z", "\u{00E9}"], ["A", "Q", "Z"], ["0", "1", "9"], ["中", "文", "あ"], ["@", ".", "!", "#"],
        ["😀", "©"], [" ", "\u{3000}", "\u{00A0}"], ["\n", "\r", "\u{0085}"],
    ]

    static func names(_ word: String, in code: some StringProtocol) -> Bool {
        String(code).range(of: #"\b\#(word)\b"#, options: .regularExpression) != nil
    }

    /// The log tells the character's general category, by its name or its two letters.
    @Test func r8_theLogTellsTheGeneralCategory() {
        for kind in Self.kinds {
            let said = FieldReading.kind(of: kind.character)
            #expect(Self.names(kind.category, in: said) || Self.names(kind.code, in: said),
                    "\(kind.character.unicodeScalars.map { String($0.value, radix: 16) }): \"\(said)\" tells no \(kind.category)")
        }
    }

    /// It tells whether the character is a line break or a blank: within one category (control characters) a line break,
    /// a blank and neither are told apart, and line breaks of that category alike.
    @Test func r8_theLogTellsALineBreakAndABlank() {
        let lineBreak = FieldReading.kind(of: "\n"), blank = FieldReading.kind(of: "\t"), neither = FieldReading.kind(of: "\u{0001}")
        #expect(lineBreak != neither, "a line break told as a control character that is none: \(lineBreak)")
        #expect(blank != neither, "a blank told as a control character that is none: \(blank)")
        #expect(lineBreak != blank, "a line break and a blank told alike: \(lineBreak)")
        for other in ["\r", "\u{000B}", "\u{000C}", "\u{0085}"] {
            #expect(FieldReading.kind(of: other) == lineBreak, "\(other.unicodeScalars.map(\.value)): not told as a line break")
        }
    }

    /// Never the character itself: characters of one kind are told alike (nothing tells which), a character outside
    /// ASCII never appears, nor the text before the last character.
    @Test func r8_theLogNeverHoldsTheCharacter() {
        for group in Self.alike {
            let said = Set(group.map { FieldReading.kind(of: $0) })
            #expect(said.count == 1, "\(group.map { $0.unicodeScalars.map(\.value) }) told apart: \(said)")
        }
        for character in ["中", "\u{00E9}", "😀", "あ", "©", "Ж"] {
            let said = FieldReading.kind(of: character)
            #expect(!said.contains(character), "\"\(said)\" holds the character")
            let hex = character.unicodeScalars.map { String($0.value, radix: 16, uppercase: true) }
            #expect(!hex.contains { said.uppercased().contains($0) && $0.count > 2 }, "\"\(said)\" holds its code point")
        }
        let said = FieldReading.kind(of: "placeholder secret 1")
        for word in ["placeholder", "secret"] {
            #expect(!said.contains(word), "\"\(said)\" holds the text before the character")
        }
    }

    /// The lines the read of what is before the caret logs: each at debug level (os's `debug` or `trace`), none through
    /// print, NSLog or os_log; none interpolates the field's text (the string read back, the client, its substring) but
    /// through `kind(of:)`; the caret's place is logged, and the kind of the character read back.
    @Test func r8_theBeforeCaretLinesAreDebugAndInterpolateNoTextOfTheField() throws {
        let file = "Sources/AllInOneIMEMac/FieldReading.swift"
        let read = try #require(try Source.functions(in: file).first { $0.name == "beforeCaret" }, "no beforeCaret")
        let body = read.body
        #expect(body.range(of: #"\b(print|NSLog|os_log|debugPrint|dump)\s*\("#, options: .regularExpression) == nil,
                "beforeCaret logs outside os's Logger")
        let call = try NSRegularExpression(pattern: #"\b\w+\s*\.\s*(debug|trace|info|notice|log|warning|error|fault|critical)\s*\("#)
        let calls = call.matches(in: body, range: NSRange(body.startIndex..., in: body))
        #expect(!calls.isEmpty, "beforeCaret logs nothing")
        var interpolations: [String] = []
        for match in calls {
            let level = String(body[try #require(Range(match.range(at: 1), in: body))])
            #expect(["debug", "trace"].contains(level), "beforeCaret logs at \(level)")
            let open = try #require(Range(match.range, in: body)).upperBound
            let arguments = try #require(Self.balanced(body, from: body.index(before: open)), "a log call's parentheses don't close")
            interpolations += Self.interpolations(in: arguments)
        }
        let textNames = #"\b(before|target|attributedSubstring|string|text|characters|substring)\b"#
        for expression in interpolations {
            let rest = expression.replacingOccurrences(of: #"(\w+\s*\.\s*)?kind\s*\(\s*of:[^)]*\)"#, with: "", options: .regularExpression)
            #expect(rest.range(of: textNames, options: .regularExpression) == nil, "beforeCaret logs the field's text: \\(\(expression))")
        }
        #expect(interpolations.contains { $0.range(of: #"\bkind\s*\(\s*of:"#, options: .regularExpression) != nil },
                "beforeCaret doesn't log what kind of character is before the caret: \(interpolations)")
        #expect(interpolations.contains { Self.names("location", in: $0) }, "beforeCaret doesn't log where the caret is: \(interpolations)")
    }

    /// From the parenthesis at `open` to the one closing it; nil where none closes.
    static func balanced(_ code: String, from open: String.Index) -> String? {
        var depth = 0
        var index = open
        while index < code.endIndex {
            if code[index] == "(" { depth += 1 }
            if code[index] == ")" {
                depth -= 1
                if depth == 0 { return String(code[open...index]) }
            }
            index = code.index(after: index)
        }
        return nil
    }

    /// The expressions interpolated in `code`'s string literals (`\(…)`), each without its parentheses.
    static func interpolations(in code: String) -> [String] {
        var found: [String] = []
        var rest = code.startIndex..<code.endIndex
        while let start = code.range(of: "\\(", range: rest) {
            let open = code.index(before: start.upperBound)
            guard let whole = balanced(code, from: open) else { break }
            found.append(String(whole.dropFirst().dropLast()))
            rest = code.index(open, offsetBy: whole.count)..<code.endIndex
        }
        return found
    }
}
