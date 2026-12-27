import Foundation

enum AutocompleteChatSettingsChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    struct Shown: Codable {
        var text: String
        var lines: Int?
    }

    struct Item: Codable {
        var title: String
        var enabled: Bool
        var destination: Bool
    }

    struct Told: Codable {
        var page: [Shown] = []
        var card: [Shown] = []
        var privacy: [Shown] = []
        var ai: [Shown] = []
        var menu: [Item] = []
        var afterChange = ""
    }

    static let report: Result<[String: Told], Error> = Result { try run() }

    static func run() throws -> [String: Told] {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("autocomplete-chat-settings-\(UUID().uuidString)", isDirectory: true)
        let home = scratch.appendingPathComponent("home", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        let executable = try compile(in: scratch)
        let answer = home.appendingPathComponent("answer.json"), log = home.appendingPathComponent("output.log")
        fm.createFile(atPath: log.path, contents: nil)
        let output = try FileHandle(forWritingTo: log)
        defer { try? output.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [answer.path]
        process.currentDirectoryURL = AuditCSource.root
        process.environment = ProcessInfo.processInfo.environment.merging([
            "CFFIXED_USER_HOME": home.path, "HOME": home.path, "AWS_CONFIG_FILE": "/nonexistent",
            "AWS_SHARED_CREDENTIALS_FILE": "/nonexistent", "ALLINONEIME_LOGIN_SHELL_TIMEOUT": "2",
        ]) { $1 }
        process.standardOutput = output
        process.standardError = output
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0, let data = try? Data(contentsOf: answer) else {
            throw Failure(description: "the child failed (\(process.terminationStatus)):\n"
                          + ((try? String(contentsOf: log, encoding: .utf8)) ?? "").suffix(3000))
        }
        return try JSONDecoder().decode([String: Told].self, from: data)
    }

    private static func compile(in scratch: URL) throws -> URL {
        let sources = AuditCSource.root.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `let arguments = …`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("autocomplete-chat-settings")
        let swift = try SourceCompiler.compile(repository: AuditCSource.root, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }
            throw Failure(description: errors.isEmpty ? swift.output : errors.joined(separator: "\n"))
        }
        return executable
    }

    static let harness = #"""

    import SwiftUI

    Platform.current.secrets = .inMemory()

    struct ChatTold: Codable {
        struct Shown: Codable { var text: String; var lines: Int? }
        struct Item: Codable { var title: String; var enabled: Bool; var destination: Bool }
        var page: [Shown] = [], card: [Shown] = [], privacy: [Shown] = [], ai: [Shown] = []
        var menu: [Item] = []
        var afterChange = ""
    }

    func texts(in view: Any, lines: Int? = nil, depth: Int = 0) -> [ChatTold.Shown] {
        guard depth < 60 else { return [] }
        if let text = view as? Text { return words(of: text).map { [ChatTold.Shown(text: $0, lines: lines)] } ?? [] }
        if let row = view as? HelpTitle { return [ChatTold.Shown(text: row.title, lines: lines)] }
        let mirror = Mirror(reflecting: view)
        guard mirror.displayStyle != .class else { return [] }
        var lines = lines
        for child in mirror.children where child.label == "modifier" {
            guard String(describing: type(of: child.value)).hasPrefix("_EnvironmentKeyWritingModifier<Optional<Int>>") else { continue }
            lines = Mirror(reflecting: child.value).children.first { $0.label == "value" }?.value as? Int ?? lines
        }
        return mirror.children.flatMap { texts(in: $0.value, lines: lines, depth: depth + 1) }
    }

    func words(of text: Text) -> String? {
        for child in Mirror(reflecting: text).children where child.label == "storage" {
            for part in Mirror(reflecting: child.value).children {
                if let words = part.value as? String { return words }
            }
        }
        return nil
    }

    MainActor.assumeIsolated {
        SettingsModel.looksUpKeys = false
        Platform.current.machineID = "test-mac-one"
        AutocompleteSwitch.foundAnother = {}
        let signedIn = try? JSONDecoder().decode(HostedAccount.self, from: Data(#"{"email":"a@example.org","freeLimit":20,"freeRemaining":3,"credits":0,"plan":"free"}"#.utf8))
        guard let signedIn, (try? APIKeys.save("test-session-not-a-real-one", for: .hosted)) != nil else { exit(7) }
        let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
        guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path),
              let controller = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
            print("FAIL no home of the test's own, or no input controller")
            exit(3)
        }
        _ = NSApplication.shared
        try? FileManager.default.createDirectory(at: Config.defaultURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        var told: [String: ChatTold] = [:]
        var written = 0
        for language in ["en", "zh"] {
            for provider in [Provider.anthropic, .apple, .hosted] {
                for autocomplete in [true, false] {
                    for window in [true, false] {
                        for hiding in [true, false] {
                            UIText.choice = language
                            var config = Config.default
                            config.uiLanguage = language
                            config.provider = provider
                            config.anthropic.model = "claude-haiku-5-5"
                            config.turnAutocomplete(autocomplete)
                            config.agentPageContext = window
                            config.redaction.enabled = hiding
                            config.checkForUpdates = false
                            guard let data = try? JSONEncoder().encode(config), (try? data.write(to: Config.defaultURL)) != nil else { exit(4) }
                            written += 1
                            try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_700_000_000 + Double(written))],
                                                                   ofItemAtPath: Config.defaultURL.path)
                            guard LiveConfig.current.agentPageContext == window, LiveConfig.current.provider == provider,
                                  LiveConfig.current.redaction.enabled == hiding, LiveConfig.current.autocomplete == autocomplete else {
                                print("FAIL the config wasn't read again")
                                exit(5)
                            }
                            let model = SettingsModel(configURL: Config.defaultURL, persists: false)
                            model.account = signedIn
                            var one = ChatTold()
                            one.page = texts(in: SettingsView(model: model, page: .autocomplete).autocompleteSection)
                            one.privacy = texts(in: PrivacySection(model: model).body)
                            one.ai = [SettingsPage.ai, .connection].flatMap { texts(in: SettingsView(model: model, page: $0).pageContent) }
                            let panel = FloatingPanel(sources: .live)
                            panel.setAutocomplete(nil)
                            one.card = texts(in: AutocompleteWidget(panel: panel).body)
                            one.menu = controller.addingAutocomplete(to: NSMenu()).items.map {
                                .init(title: $0.title, enabled: $0.isEnabled, destination: $0.tag == AllInOneIMEInputController.autocompleteDestinationTag)
                            }
                            one.afterChange = AssistantModel.autocompleteOn([.autocomplete(true)])
                            told["\(language) \(provider.rawValue) \(autocomplete) \(window) \(hiding)"] = one
                        }
                    }
                }
            }
        }
        guard let data = try? JSONEncoder().encode(told) else { exit(6) }
        try? data.write(to: URL(fileURLWithPath: arguments[0]))
    }
    exit(0)
    """#
}
