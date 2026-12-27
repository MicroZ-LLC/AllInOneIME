import AllInOneIMECore
import AllInOneIMEMac
import AppKit

enum TerminalLauncher {
    static let claudePath: String? = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin/claude", "\(home)/.claude/local/claude", "/opt/homebrew/bin/claude",
                "/usr/local/bin/claude"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }()

    static func agent(_ arguments: [String], prompt: String, directory: String? = nil) throws {
        guard !arguments.isEmpty else { return }
        var argv = arguments
        if let agent = ClaudeSessionMac.agent(program: argv[0]), let found = ClaudeSessionMac.program(agent) {
            argv[0] = found.path
        }
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("AllInOneIME", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let hourAgo = Date().addingTimeInterval(-3600)
        for name in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] where (name.hasPrefix("agent-prompt-") || name.hasPrefix("claude-prompt-")) && name.hasSuffix(".txt") {
            let url = folder.appendingPathComponent(name)
            if let modified = (try? files.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date, modified < hourAgo {
                try? files.removeItem(at: url)
            }
        }
        let file = folder.appendingPathComponent("agent-prompt-\(UUID().uuidString).txt")
        let prompt = argv.last != "--" && prompt.hasPrefix("-") ? " " + prompt : prompt
        guard files.createFile(atPath: file.path, contents: Data(prompt.utf8), attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: file.path])
        }
        do {
            try launch(argv, name: "agent", directory: directory, promptFile: file)
        } catch {
            try? files.removeItem(at: file)
            throw error
        }
    }

    static func launch(_ argv: [String], name: String = "command", directory: String? = nil, promptFile: URL? = nil,
                       unless isOver: @escaping @Sendable () -> Bool = { false },
                       ended: @escaping @Sendable (_ opened: Bool) -> Void = { _ in }) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AllInOneIME", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = folder.appendingPathComponent("\(name)-\(UUID().uuidString)")
        let scriptURL = base.appendingPathExtension("command")
        let marker = base.appendingPathExtension("started")
        let changeDirectory = directory.map { "cd \(shellQuote($0)) 2>/dev/null || cd ~ || exit 1" } ?? "cd ~ || exit 1"
        let readPrompt = promptFile.map {
            "prompt=\"$(cat -- \(shellQuote($0.path)); printf x)\"; prompt=\"${prompt%x}\"; rm -f -- \(shellQuote($0.path))\n"
        } ?? ""
        let kept = SessionAgent.environmentVariables.filter { $0.hasPrefix("CLAUDE_CODE_") }.joined(separator: "|")
        func write(path: String) throws {
            let script = """
                #!/bin/zsh -f
                : > \(shellQuote(marker.path))
                rm -f -- "$0"
                export PATH=\(shellQuote(path))
                for name in ${(k)parameters[(I)CLAUDE_CODE_*]}; do case $name in (\(kept)) ;; (*) unset $name ;; esac; done
                unset -m CLAUDECODE CLAUDE_PID CLAUDE_EFFORT AI_AGENT CLAUDE_PROJECT_DIR CLAUDE_PLUGIN_ROOT CLAUDE_PLUGIN_DATA 'CLAUDE_BG_*' 'CLAUDE_BRIDGE_*'
                \(changeDirectory)
                \(readPrompt)exec \(argv.map(shellQuote).joined(separator: " "))\(promptFile == nil ? "" : " \"$prompt\"")

                """
            try Data(script.utf8).write(to: scriptURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)
        }
        let shellAnswered = ShellEnvironment.readiness.isReady
        try write(path: ShellEnvironment.path)
        DispatchQueue.global().async {
            defer { try? FileManager.default.removeItem(at: marker) }
            if !shellAnswered { try? write(path: ShellEnvironment.path) }
            let giveUp: @Sendable () -> Void = {
                try? FileManager.default.removeItem(at: scriptURL)
                ended(false)
            }
            if isOver() { return giveUp() }
            if runWhenReady(scriptURL, marker: marker) { return ended(true) }
            DispatchQueue.main.async {
                if isOver() { return DispatchQueue.global().async(execute: giveUp) }
                let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
                NSWorkspace.shared.open([scriptURL], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
                ended(true)
            }
        }
    }

    private static func runWhenReady(_ script: URL, marker: URL) -> Bool {
        let terminalRunning = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Terminal").isEmpty == false
        let open = terminalRunning
            ? ["tell application \"Terminal\"", "activate", "do script \"\"", "return {id of front window, tty of selected tab of front window}", "end tell"]
            : ["tell application \"Terminal\"", "activate",
               "repeat 50 times", "if (count of windows) > 0 then exit repeat", "delay 0.1", "end repeat",
               "if (count of windows) = 0 then do script \"\"", "activate", "return {id of front window, tty of selected tab of front window}", "end tell"]
        guard let tab = osascript(open).flatMap(openedTab) else { return false }
        let started = Date()
        while Date().timeIntervalSince(started) < 8 {
            Thread.sleep(forTimeInterval: 0.2)
            let contents: String
            do {
                guard let told = try osascriptInTime(["tell application \"Terminal\" to get contents of \(tab)"]) else {
                    return true
                }
                contents = told
            } catch {
                log.error("Terminal didn't tell its window's contents in time: the command isn't typed into it")
                return false
            }
            let lines = contents.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            if lines.contains(where: { !$0.isEmpty && !$0.hasPrefix("Last login") }) {
                Thread.sleep(forTimeInterval: 0.3)
                break
            }
        }
        _ = osascript(["tell application \"Terminal\"",
                       "do script \"exec \" & quoted form of \"\(script.path)\" in \(tab)", "end tell"])
        for _ in 0..<50 where !FileManager.default.fileExists(atPath: marker.path) { Thread.sleep(forTimeInterval: 0.1) }
        if !FileManager.default.fileExists(atPath: marker.path) { log.error("Terminal didn't run the command in time") }
        return true
    }

    private static func openedTab(_ told: String) -> String? {
        let parts = told.components(separatedBy: ", ")
        guard let windowID = Int(parts[0]) else { return nil }
        guard parts.count == 2, parts[1].hasPrefix("/dev/") else { return "(selected tab of window id \(windowID))" }
        return "(first tab of window id \(windowID) whose tty is \"\(parts[1])\")"
    }

    private static func osascript(_ lines: [String]) -> String? {
        try? osascriptInTime(lines)
    }

    private static func osascriptInTime(_ lines: [String]) throws -> String? {
        let result: ProcessOutput.Result
        do {
            result = try Osascript.run(lines.flatMap { ["-e", $0] })
        } catch let timedOut as ProcessOutput.TimedOut {
            throw timedOut
        } catch {
            return nil
        }
        guard result.status == 0 else { return nil }
        return String(decoding: result.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func shellQuote(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
