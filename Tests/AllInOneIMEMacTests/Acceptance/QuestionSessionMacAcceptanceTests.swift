import AppKit
import Foundation
import Testing

struct QuestionSessionMacAcceptanceTests {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func read(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
    }

    func code(_ path: String) throws -> String {
        Self.withoutComments(try read(path))
    }

    static func withoutComments(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> Substring in
                guard let comment = line.range(of: "//") else { return line }
                return line[..<comment.lowerBound]
            }
            .joined(separator: "\n")
    }

    func inputMethodSources() throws -> [(name: String, code: String)] {
        let folder = Self.root.appendingPathComponent("Sources/AllInOneIME")
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }.sorted()
        return try files.map { ($0, try code("Sources/AllInOneIME/" + $0)) }
    }

    func braces(in code: String, from start: String.Index) -> String? {
        guard let open = code[start...].firstIndex(of: "{") else { return nil }
        var depth = 0
        for index in code[open...].indices {
            if code[index] == "{" { depth += 1 }
            if code[index] == "}" {
                depth -= 1
                if depth == 0 { return String(code[open...index]) }
            }
        }
        return nil
    }

    func body(of name: String, in code: String) -> String? {
        code.range(of: "func \(name)(").flatMap { braces(in: code, from: $0.upperBound) }
    }

    func reached(from text: String, in code: String) -> String {
        var all = text
        var seen: Set<String> = []
        var waiting = [text]
        while let next = waiting.popLast() {
            for piece in next.split(separator: "(", omittingEmptySubsequences: false).dropLast() {
                let name = String(piece.reversed().prefix { $0.isLetter || $0.isNumber || $0 == "_" }.reversed())
                guard !name.isEmpty, seen.insert(name).inserted, let body = body(of: name, in: code) else { continue }
                all += "\n" + body
                waiting.append(body)
            }
        }
        return all
    }

    @Test func theQuestionPagesTellHowToOpenEachSession() throws {
        let english = try read("docs/question.md")
        let section = try #require(english.range(of: "To open the session yourself").map { String(english[$0.lowerBound...].prefix(1500)) })
        #expect(section.contains("claude-session") && section.contains("claude --resume AllInOneIME"), "Claude Code")
        #expect(section.contains("codex resume AllInOneIME"), "Codex")
        #expect(section.contains("antigravity-session") && (section.contains("agy --continue") || section.contains("agy --conversation")),
                "Antigravity")
        #expect(!section.contains("gemini-session") && !section.contains("gemini --resume"), "Gemini CLI's session is gone")
        #expect(section.contains("kiro-session") && section.contains("kiro-cli chat --resume"), "Kiro CLI")
        let readme = try read("README.md")
        #expect(!readme.contains("gemini-session") && !readme.contains("gemini --resume"), "README.md: Gemini CLI's session is gone")
        let chinese = try read("docs/zh-CN/question.md")
        for needle in ["claude --resume AllInOneIME", "codex resume AllInOneIME", "antigravity-session", "kiro-session", "kiro-cli chat --resume"] {
            #expect(chinese.contains(needle), "docs/zh-CN/question.md: \(needle)")
        }
        #expect(chinese.contains("agy --continue") || chinese.contains("agy --conversation"), "docs/zh-CN/question.md: agy")
        #expect(!chinese.contains("gemini-session"), "docs/zh-CN/question.md: Gemini CLI's session is gone")
        #expect(try !read("README.zh-CN.md").contains("gemini-session"), "README.zh-CN.md: Gemini CLI's session is gone")
    }

    @Test func nothingLooksAtTheSignInAtLaunch() throws {
        for (name, code) in try inputMethodSources() {
            if code.contains("checkAvailability(") {
                #expect(["ClaudeSessionMac.swift", "ClaudeSessionSettings.swift"].contains(name), "\(name) looks at the sign-in")
            }
            for line in code.split(separator: "\n") where line.contains(".prewarm(") {
                #expect(!line.contains("ClaudeSessionMac") && !line.contains("session.prewarm") && !line.contains("manager"),
                        "\(name) starts a session: \(line)")
            }
            #expect(!code.contains("questionSessionChecked("), "\(name) looks at the sign-in")
        }
        let main = try code("Sources/AllInOneIME/main.swift")
        #expect(!main.contains("ClaudeSessionMac"), "launch touches the sessions")
    }

    @Test func showingCLICardsUsesTheCachedSignIn() throws {
        for (name, code) in try inputMethodSources() {
            #expect(!code.contains("refreshSessions(force: true)"), "\(name) forces a look at the sign-ins")
            for line in code.split(separator: "\n") where line.contains("ClaudeSessionMac.checkAvailability(") {
                #expect(!line.contains("force: true"), "\(name) forces a look at a sign-in: \(line)")
            }
        }
        let mac = try code("Sources/AllInOneIME/ClaudeSessionMac.swift")
        let check = try #require(mac.range(of: "static func checkAvailability").map { String(mac[$0.lowerBound...].prefix(900)) })
        #expect(check.contains("force: Bool = false") && check.contains("managers"), "\(check)")
        #expect(check.contains("force ? session.checkAvailability(force: true) : session.checkAvailability()"), "\(check)")
    }

    @Test func everySessionGetsItsAgentsEnvironment() throws {
        let mac = try code("Sources/AllInOneIME/ClaudeSessionMac.swift")
        let launcher = try #require(mac.range(of: "private static func launcher").map { String(mac[$0.lowerBound...].prefix(500)) })
        #expect(launcher.contains("backend.environment") && launcher.contains("merging"))
        #expect(mac.contains("launcher: launcher(ClaudeCodeBackend()"))
        let session = try #require(mac.range(of: "private static func session").map { String(mac[$0.lowerBound...].prefix(400)) })
        #expect(session.contains("launcher(backend"))
        for backend in ["CodexBackend()", "AntigravityBackend()", "ACPBackend.kiro"] {
            #expect(mac.contains("session(\(backend))"), "\(backend)")
        }
        #expect(!mac.contains("ACPBackend.gemini"), "Gemini CLI's session is still started")
        for (name, code) in try inputMethodSources() {
            #expect(!code.contains("ALLINONEIME_SESSION") && !code.contains("sessionVariable"), "\(name) sets the session's variable")
        }
        let handOff = try #require(mac.range(of: "static func handOff(").map { String(mac[$0.lowerBound...].prefix(1200)) })
        #expect(!handOff.contains("environment"), "the hand-off is given an environment of the session's: \(handOff)")
    }

    @Test func theUsersGeminiAndCodexSettingsAreNeverWritten() throws {
        var sources = try inputMethodSources().map(\.code)
        let core = try CoreCheckout.file("Sources/AllInOneIMECore")
        for name in try FileManager.default.contentsOfDirectory(atPath: core.path) where name.hasSuffix(".swift") {
            let text = try String(contentsOf: core.appendingPathComponent(name), encoding: .utf8)
            sources.append(Self.withoutComments(text))
        }
        for code in sources {
            for line in code.split(separator: "\n")
            where line.contains("config.toml") || line.contains(".codex") || line.contains("CODEX_HOME") {
                #expect(!line.contains(".write(") && !line.contains("createFile") && !line.contains("copyItem")
                        && !line.contains("moveItem") && !line.contains("removeItem"), "\(line)")
            }
            for line in code.split(separator: "\n") where line.contains(".gemini") || line.contains("GeminiCli") {
                #expect(!line.contains(".write(") && !line.contains("createFile") && !line.contains("copyItem"), "\(line)")
            }
        }
    }

    @Test func pickingABackendEndsTheSessions() throws {
        let settings = try code("Sources/AllInOneIME/ClaudeSessionSettings.swift")
        let set = try #require(settings.range(of: "set: { backend in").map { String(settings[$0.lowerBound...].prefix(400)) })
        #expect(set.contains("questionBackend = backend") && set.contains("session.stop()"))
    }

    @Test func theAIPickerIsOneChoiceWithNoAutomatic() throws {
        let picker = try code("Sources/AllInOneIME/AIPicker.swift") + "\n" + (try code("Sources/AllInOneIME/ClaudeSessionSettings.swift"))
        #expect(picker.contains("AIChoice.groups("))
        for word in ["Automatic", "automatic", "自动"] { #expect(!picker.contains(word), "the AI picker says \(word)") }
        for (name, code) in try inputMethodSources() {
            #expect(!code.contains("$model.config.provider") && !code.contains("$model.config.questionBackend")
                    && !code.contains("ForEach(Provider.offered") && !code.contains("QuestionBackend.allCases"),
                    "\(name) has a picker of its own for the provider or the questions")
        }
    }

    @Test func theSignInIsLookedAtOnlyOnTheAIPageAndAsACLIIsPicked() throws {
        for (name, code) in try inputMethodSources() where code.contains("refreshSessions(") || code.contains("checkAvailability(") {
            #expect(["ClaudeSessionMac.swift", "ClaudeSessionSettings.swift"].contains(name), "\(name) looks at a sign-in")
        }
        let main = try code("Sources/AllInOneIME/main.swift")
        #expect(!main.contains("refreshSessions(") && !main.contains("checkAvailability(") && !main.contains("aiPageShown("),
                "launch looks at a sign-in")
        let settings = try code("Sources/AllInOneIME/ClaudeSessionSettings.swift")
        let chooseBody = try #require(body(of: "choose", in: settings))
        #expect(!chooseBody.contains("refreshSessions") && !chooseBody.contains("checkAvailability"), "\(chooseBody)")
        let set = try #require(settings.range(of: "set: { backend in").flatMap { braces(in: settings, from: $0.lowerBound) })
        let refresh = try #require(set.range(of: "refreshSessions()"), "a CLI picked isn't looked at: \(set)")
        #expect(set[..<refresh.lowerBound].contains("if backend != nil"), "a provider picked looks at the CLIs: \(set)")
        #expect(set[..<refresh.lowerBound].contains("questionSessionAgent != before"), "the same CLI picked again is looked at: \(set)")
    }

    @Test func aCLIOnlyInADesktopAppCountsAsInstalled() throws {
        let mac = try code("Sources/AllInOneIME/ClaudeSessionMac.swift")
        let claude = try #require(mac.range(of: "static var claudeURL").map { String(mac[$0.lowerBound...].prefix(300)) })
        #expect(claude.contains("desktopBundled(.claude)"), "\(claude)")
        let program = try #require(mac.range(of: "static func program(").map { String(mac[$0.lowerBound...].prefix(300)) })
        #expect(program.contains("desktopBundled(agent)"), "\(program)")
        #expect(mac.contains("executable: { claudeURL }") && mac.contains("executable: { program(backend.agent) }"))
        let handOff = try #require(mac.range(of: "static func handOff(").map { String(mac[$0.lowerBound...].prefix(400)) })
        #expect(handOff.contains("program(session.backend.agent)"), "\(handOff)")
        let bundled = try #require(mac.range(of: "static func desktopBundled(").map { String(mac[$0.lowerBound...].prefix(1400)) })
        #expect(bundled.contains("com.openai.codex") && bundled.contains("Contents/Resources/codex-cli/bin/codex"))
        #expect(bundled.contains("Library/Application Support/Claude/claude-code") && bundled.contains("claude.app/Contents/MacOS/claude"))

        let fm = FileManager.default
        let root = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Claude/claude-code")
        if let versions = try? fm.contentsOfDirectory(atPath: root.path), !versions.isEmpty {
            let found = versions.contains { version in
                ((try? fm.contentsOfDirectory(atPath: root.appendingPathComponent(version).path)) ?? []).contains { hash in
                    fm.isExecutableFile(atPath: root.appendingPathComponent("\(version)/\(hash)/claude.app/Contents/MacOS/claude").path)
                }
            }
            #expect(found, "the Claude app's Claude Code isn't where the input method looks: \(versions)")
        }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") {
            #expect(fm.isExecutableFile(atPath: app.appendingPathComponent("Contents/Resources/codex-cli/bin/codex").path),
                    "the ChatGPT app's codex isn't where the input method looks: \(app.path)")
        }
    }
}
