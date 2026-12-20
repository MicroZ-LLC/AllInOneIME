import Foundation
import Testing

struct TerminalComesToFrontAcceptanceTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let launcher = "Sources/AllInOneIME/TerminalLauncher.swift"

    static func code(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    static func body(of declaration: String, in code: String) -> String? {
        guard let start = code.range(of: declaration), let open = code[start.upperBound...].firstIndex(of: "{") else {
            return nil
        }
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

    static func literals(_ code: String) -> [String] {
        let characters = Array(code)
        var found: [String] = [], index = 0
        func at(_ offset: Int) -> Character? { characters.indices.contains(offset) ? characters[offset] : nil }
        while index < characters.count {
            guard characters[index] == "\"" else {
                index += 1
                continue
            }
            if at(index + 1) == "\"", at(index + 2) == "\"" {
                var text = ""
                index += 3
                while index < characters.count, !(characters[index] == "\"" && at(index + 1) == "\"" && at(index + 2) == "\"") {
                    if characters[index] == "\\", let next = at(index + 1), next == "\"" || next == "\\" {
                        text.append(next)
                        index += 2
                        continue
                    }
                    text.append(characters[index])
                    index += 1
                }
                index += 3
                found += text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                continue
            }
            var text = ""
            index += 1
            while index < characters.count, characters[index] != "\"", characters[index] != "\n" {
                if characters[index] == "\\", let next = at(index + 1) {
                    if next == "(" {
                        var depth = 0
                        while index < characters.count {
                            let character = characters[index]
                            text.append(character)
                            index += 1
                            if character == "(" { depth += 1 }
                            if character == ")" {
                                depth -= 1
                                if depth == 0 { break }
                            }
                        }
                        continue
                    }
                    text.append(next == "n" ? "\n" : next)
                    index += 2
                    continue
                }
                text.append(characters[index])
                index += 1
            }
            index += 1
            found.append(text)
        }
        return found
    }

    static func scripts(_ code: String) -> [[String]] {
        var scripts: [[String]] = [], current: [String]?
        for literal in literals(code) {
            let line = literal.trimmingCharacters(in: .whitespaces)
            if current == nil {
                guard line.hasPrefix("tell application \"Terminal\"") else { continue }
                if line != "tell application \"Terminal\"" {
                    scripts.append([line])
                    continue
                }
                current = [line]
                continue
            }
            current?.append(line)
            if line == "end tell", let script = current {
                scripts.append(script)
                current = nil
            }
        }
        return scripts
    }

    static func activates(_ line: String) -> Bool {
        line.split(whereSeparator: { $0 == " " || $0 == "\t" }).contains("activate")
    }

    static func opensAWindow(_ line: String) -> Bool { line.contains("do script \"\"") }

    static func shown(_ script: [String]) -> String { script.joined(separator: " ⏎ ") }

    @Test func notRunning_terminalIsActivatedAgainOnceItsWindowExists() throws {
        let scripts = Self.scripts(try Self.code(Self.launcher))
        try #require(!scripts.isEmpty, "no AppleScript to Terminal found in \(Self.launcher)")
        let notRunning = try #require(scripts.first { script in
            script.contains("end repeat") && script.contains { $0.contains("count of windows") }
        }, "no script waits for Terminal's own window: \(scripts.map(Self.shown))")
        let waited = try #require(notRunning.lastIndex(of: "end repeat"))
        let fallback = try #require(notRunning.indices.last { notRunning[$0].contains("count of windows") && Self.opensAWindow(notRunning[$0]) },
                                    "no window opened when Terminal opened none: \(Self.shown(notRunning))")
        #expect(fallback > waited, "the fallback comes before the wait ends: \(Self.shown(notRunning))")
        let windowExists = max(waited, fallback)
        let returns = notRunning.indices.first { $0 > windowExists && notRunning[$0].hasPrefix("return") } ?? notRunning.count
        let activatedAfter = notRunning.indices.filter { $0 > windowExists && $0 < returns && Self.activates(notRunning[$0]) }
        #expect(!activatedAfter.isEmpty,
                "Terminal isn't activated once its window exists, only when it was started: \(Self.shown(notRunning))")
    }

    @Test func notRunning_theScriptStillStartsTerminalAndReturnsItsWindow() throws {
        let scripts = Self.scripts(try Self.code(Self.launcher))
        let notRunning = try #require(scripts.first { $0.contains("end repeat") }, "\(scripts.map(Self.shown))")
        let waited = try #require(notRunning.firstIndex { $0.hasPrefix("repeat") })
        #expect(notRunning[..<waited].contains { Self.activates($0) || $0 == "launch" },
                "nothing starts Terminal before the wait: \(Self.shown(notRunning))")
        #expect(notRunning.contains { $0.hasPrefix("return") && $0.contains("front window") }, "\(Self.shown(notRunning))")
    }

    @Test func running_terminalIsStillActivated() throws {
        let scripts = Self.scripts(try Self.code(Self.launcher))
        let notRunning = scripts.first { $0.contains("end repeat") }
        let running = scripts.filter { script in script != notRunning && script.contains(where: Self.opensAWindow) }
        try #require(!running.isEmpty || notRunning != nil, "no script opens a Terminal window: \(scripts.map(Self.shown))")
        for script in running {
            let returns = script.firstIndex { $0.hasPrefix("return") } ?? script.count
            #expect(script[..<returns].contains(where: Self.activates), "not activated: \(Self.shown(script))")
        }
    }

    @Test func everyEntryPointGoesThroughTheSamePath() throws {
        let code = try Self.code(Self.launcher)
        let agent = try #require(Self.body(of: "static func agent(", in: code), "no TerminalLauncher.agent")
        #expect(agent.contains("launch("), "agent doesn't go through launch: \(agent)")
        let launch = try #require(Self.body(of: "static func launch(", in: code), "no TerminalLauncher.launch")
        #expect(launch.contains("runWhenReady("), "launch doesn't go through runWhenReady: \(launch)")
        let ready = try #require(Self.body(of: "func runWhenReady(", in: code), "no runWhenReady")
        #expect(ready.contains("osascript("), "runWhenReady runs no script: \(ready)")
    }

    @Test func everyCallerOpensTerminalThroughTheLauncher() throws {
        let callers: [(file: String, call: String)] = [
            ("SessionServices+Mac.swift", "services.continueInAgent = { try TerminalLauncher.agent("),
            ("SessionServices+Mac.swift", "services.runInTerminal = { try TerminalLauncher.agent("),
            ("SessionServices+Mac.swift", "services.launchInTerminal = { try TerminalLauncher.launch("),
            ("ClaudeSessionMac.swift", "TerminalLauncher.agent("),
            ("AgentMonitor.swift", "TerminalLauncher.launch("),
            ("AWSProfileSettings.swift", "TerminalLauncher.launch("),
        ]
        for (file, call) in callers {
            #expect(try Self.code("Sources/AllInOneIME/" + file).contains(call), "\(file) doesn't call \(call)")
        }
        let folder = Self.root.appendingPathComponent("Sources/AllInOneIME")
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path)
        where name.hasSuffix(".swift") && name != "TerminalLauncher.swift" {
            let tells = Self.literals(try Self.code("Sources/AllInOneIME/" + name)).filter { $0.contains("application \"Terminal\"") }
            #expect(tells.isEmpty, "\(name) tells Terminal itself: \(tells)")
        }
    }
}
