import AllInOneIMETestSupport
import Foundation

enum HandoffChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result {
        let started = Date()
        defer { print("HandoffChild: harness compile took \(Int(Date().timeIntervalSince(started))) s") }
        return try compile()
    }

    struct Home {
        var root: URL
        var home: URL { root.appendingPathComponent("home", isDirectory: true) }
        var programs: URL { home.appendingPathComponent(".local/bin", isDirectory: true) }
        var temporary: URL { root.appendingPathComponent("tmp", isDirectory: true) }

        func program(_ name: String) -> String { programs.appendingPathComponent(name).path }

        var environment: [String: String] {
            ["HOME": home.path, "CFFIXED_USER_HOME": home.path, "TMPDIR": temporary.path + "/",
             "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "SHELL": "/bin/zsh", "LANG": "en_US.UTF-8",
             "AWS_CONFIG_FILE": "/nonexistent", "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent"]
        }
    }

    struct Handoffs {
        var scripts: [URL]
        var kiroFolder: String
        var kiroFolderExisted: Bool
    }

    struct Started {
        var directory: String
        var arguments: [String]
        var names: Set<String>
        var values: [String: String]
    }

    static func makeHome() throws -> Home {
        let made = Home(root: TestScratch.temporary("handoff-\(UUID().uuidString)", isDirectory: true))
        let fm = FileManager.default
        try fm.createDirectory(at: made.programs, withIntermediateDirectories: true)
        try fm.createDirectory(at: made.temporary, withIntermediateDirectories: true)
        for name in ["claude", "codex", "kiro-cli", "my-agent"] {
            try fake.write(toFile: made.program(name), atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: made.program(name))
        }
        try "export PATH=\"$HOME/.local/bin:$PATH\"\n"
            .write(to: made.home.appendingPathComponent(".zprofile"), atomically: true, encoding: .utf8)
        return made
    }

    static func handOff(_ way: String, _ argv: [String], prompt: String = "", times: Int = 1, in home: Home) throws -> Handoffs {
        let executable = try compiled.get()
        let report = home.root.appendingPathComponent("report-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: report, withIntermediateDirectories: true)
        let environment = home.environment.merging([
            "HANDOFF_REPORT": report.path, "HANDOFF_PROMPT": prompt, "ALLINONEIME_LOGIN_SHELL_TIMEOUT": "20",
        ]) { $1 }
        try run(executable, [way, "\(times)"] + argv, environment: environment, log: report.appendingPathComponent("log"),
                timeout: 90)
        let read = { (name: String) in try String(contentsOf: report.appendingPathComponent(name), encoding: .utf8) }
        return try Handoffs(scripts: read("scripts").split(separator: "\n").map { URL(fileURLWithPath: String($0)) },
                            kiroFolder: read("kiro"), kiroFolderExisted: read("existed") == "true")
    }

    static func start(_ script: URL, fake name: String, in home: Home, adding: [String: String] = [:]) throws -> Started {
        let text = try String(contentsOf: script, encoding: .utf8)
        let program = home.program(name)
        let execs = text.components(separatedBy: "\n").filter { $0.hasPrefix("exec ") || $0.contains("; exec ") }
        guard let exec = execs.first, execs.count == 1, exec.contains("'\(program)'") else {
            throw Failure(description: "not run: the script's exec line doesn't name the fake \(name): \(execs)")
        }
        let record = home.root.appendingPathComponent("record-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: record, withIntermediateDirectories: true)
        let environment = home.environment.merging(adding) { $1 }.merging(["HANDOFF_RECORD": record.path]) { $1 }
        try run(URL(fileURLWithPath: "/bin/zsh"), ["-f", script.path], environment: environment,
                log: record.appendingPathComponent("log"), timeout: 30)
        let read = { (file: String) in try String(contentsOf: record.appendingPathComponent(file), encoding: .utf8) }
        let values = try read("values").split(separator: "\0").map { $0.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false) }
        return try Started(directory: read("cwd"),
                           arguments: read("arguments").split(separator: "\0", omittingEmptySubsequences: false).dropLast().map(String.init),
                           names: Set(read("names").split(separator: "\n").map(String.init)),
                           values: Dictionary(uniqueKeysWithValues: values.map { (String($0[0]), String($0[1])) }))
    }

    static func real(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else {
            let url = URL(fileURLWithPath: path)
            return path == "/" ? path : real(url.deletingLastPathComponent().path) + "/" + url.lastPathComponent
        }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    private static func run(_ executable: URL, _ arguments: [String], environment: [String: String], log: URL,
                            timeout: TimeInterval) throws {
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repository
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        let output = { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "\(executable.lastPathComponent) didn't finish in \(Int(timeout)) s:\n\(output())")
        }
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            throw Failure(description: "\(executable.lastPathComponent) failed (\(process.terminationStatus)):\n\(output())")
        }
    }

    private static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("handoff-child-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: its argument dispatch moved") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let launcher = scratch.appendingPathComponent("TerminalLauncher.swift")
        try stubbed(String(contentsOf: sources.appendingPathComponent("TerminalLauncher.swift"), encoding: .utf8))
            .write(to: launcher, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && !["main.swift", "TerminalLauncher.swift"].contains($0.lastPathComponent) }
            .map(\.path).sorted()
        let executable = scratch.appendingPathComponent("handoff")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path, launcher.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n"
                          + (errors.isEmpty ? swift.output : errors.joined(separator: "\n")))
        }
        return executable
    }

    private static func stubbed(_ source: String) throws -> String {
        guard let from = source.range(of: "private static func runWhenReady("),
              let to = source.range(of: "private static func osascript(", range: from.upperBound..<source.endIndex) else {
            throw Failure(description: "TerminalLauncher.swift: runWhenReady( isn't where it was, nothing is compiled or run")
        }
        let stub = """
            static func runWhenReady(_ script: URL, marker: URL) -> Bool {
                    handoffRecord(script)
                    return true
                }


            """
        let text = source.replacingCharacters(in: from.lowerBound..<to.lowerBound, with: stub + "    ")
            .replacingOccurrences(of: "NSWorkspace.shared.open(", with: "HandoffForbidden.open(")
            .replacingOccurrences(of: "Osascript.run(", with: "HandoffForbidden.osascript(")
        guard text.contains("handoffRecord(script)"), !text.contains("NSWorkspace.shared"), !text.contains("Osascript.run"),
              !text.contains("do script") else {
            throw Failure(description: "TerminalLauncher.swift: Terminal isn't fully stubbed out, nothing is compiled or run")
        }
        return text
    }

    private static let fake = #"""
    #!/bin/zsh -f
    pwd -P | tr -d '\n' > "$HANDOFF_RECORD/cwd"
    : > "$HANDOFF_RECORD/arguments"
    (( $# )) && printf '%s\0' "$@" > "$HANDOFF_RECORD/arguments"
    for entry in ${(0)"$(/usr/bin/env -0)"}; do print -r -- "${entry%%=*}"; done > "$HANDOFF_RECORD/names"
    : > "$HANDOFF_RECORD/values"
    for entry in ${(0)"$(/usr/bin/env -0)"}; do
        [[ $entry == (CLAUDE|ANTHROPIC|AI_AGENT|AWS_PROFILE)* ]] && printf '%s\0' "$entry" >> "$HANDOFF_RECORD/values"
    done
    exit 0

    """#

    private static let harness = #"""

    let handoffReport = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HANDOFF_REPORT"]!)

    func handoffScripts() -> [String] {
        ((try? String(contentsOf: handoffReport.appendingPathComponent("scripts"), encoding: .utf8)) ?? "")
            .split(separator: "\n").map(String.init)
    }

    func handoffRecord(_ script: URL) {
        let lines = (handoffScripts() + [script.path]).joined(separator: "\n") + "\n"
        try! lines.write(to: handoffReport.appendingPathComponent("scripts"), atomically: true, encoding: .utf8)
    }

    enum HandoffForbidden {
        static func open(_ urls: [URL], withApplicationAt: URL, configuration: NSWorkspace.OpenConfiguration) {
            fatalError("the harness never opens anything")
        }

        static func osascript(_ arguments: [String]) throws -> ProcessOutput.Result {
            fatalError("the harness never runs osascript")
        }
    }

    _ = ShellEnvironment.current
    let kiroFolder = CorePaths.dataDir.appendingPathComponent("kiro-continue", isDirectory: true).path
    guard kiroFolder.hasPrefix(ProcessInfo.processInfo.environment["HOME"]! + "/") else {
        printError("nothing handed off: the kiro folder is outside the temporary home")
        exit(1)
    }
    try! kiroFolder.write(to: handoffReport.appendingPathComponent("kiro"), atomically: true, encoding: .utf8)
    try! "\(FileManager.default.fileExists(atPath: kiroFolder))"
        .write(to: handoffReport.appendingPathComponent("existed"), atomically: true, encoding: .utf8)
    MainActor.assumeIsolated {
        let way = arguments[0]
        let argv = Array(arguments.dropFirst(2))
        let prompt = ProcessInfo.processInfo.environment["HANDOFF_PROMPT"] ?? ""
        let services = way.hasPrefix("launch") ? nil : SessionServices.mac
        for turn in 1...Int(arguments[1])! {
            do {
                switch way {
                case "launch": try TerminalLauncher.launch(argv)
                case "launch-after-one-given-up":
                    let (givenUp, name) = (DispatchSemaphore(value: 0), "given-up-\(UUID().uuidString)")
                    try TerminalLauncher.launch(argv, name: name, unless: { true }, ended: { if !$0 { givenUp.signal() } })
                    guard givenUp.wait(timeout: .now() + 20) == .success else { fatalError("it went to Terminal") }
                    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AllInOneIME")
                    guard try !FileManager.default.contentsOfDirectory(atPath: folder.path).contains(where: { $0.hasPrefix(name) }) else {
                        fatalError("its script stays")
                    }
                    try TerminalLauncher.launch(argv)
                case "continue": try services!.continueInAgent(argv, prompt)
                case "terminal": try services!.runInTerminal(argv, prompt)
                default: fatalError("unknown way \(way)")
                }
            } catch {
                printError("\(way): \(error)")
                exit(1)
            }
            let deadline = Date().addingTimeInterval(20)
            while handoffScripts().count < turn {
                guard Date() < deadline else {
                    printError("\(way): no script came to Terminal")
                    exit(1)
                }
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
    }
    exit(0)

    """#
}
