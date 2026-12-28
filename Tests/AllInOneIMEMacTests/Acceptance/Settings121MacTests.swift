import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct Settings121MacTests {
    typealias Report = Settings121Child.Report

    static let interfaces = ["en", "zh"]
    static let inUse = ["en": "In use", "zh": "正在使用"]

    static let variants = ["unset", "setUp", "checking"]
    static let appleOffered = ["unset": true, "setUp": false, "checking": true]

    static let choices = AIChoice.all.map(\.id)
    static let alwaysOffered = AIChoice.all.filter { $0 != .provider(.hosted) && $0 != .provider(.apple) }.map(\.id)

    static let statuses = ["unknown", "signedIn", "signedOut", "notInstalled", "cannotStart", "keySaved", "keyShell", "keyMissing",
                           "keyLoading", "aws", "noAWSProfile", "noAWSCredentials", "appleAvailable", "appleUnsupportedSystem",
                           "appleDeviceNotEligible", "appleNotEnabled", "appleModelNotReady"]
    static let problems = ["signedOut", "notInstalled", "cannotStart", "keyMissing", "noAWSProfile", "noAWSCredentials",
                           "appleUnsupportedSystem", "appleDeviceNotEligible", "appleNotEnabled", "appleModelNotReady"]
    static let problemTexts: [String: (en: String, zh: String)] = [
        "signedOut": ("Not signed in", "没登录"), "notInstalled": ("Not installed", "没装"), "cannotStart": ("Can't start", "启动不了"),
        "keyMissing": ("No key", "没填 Key"), "noAWSProfile": ("No such AWS profile", "没有这个 AWS profile"),
    ]

    static var pages: [(interface: String, variant: String, chosen: String)] {
        interfaces.flatMap { interface in variants.flatMap { variant in choices.map { (interface, variant, $0) } } }
    }

    @Test func everyOfferedChoiceIsACardWhileChoosing() throws {
        let report = try Settings121Child.report.get()
        for (interface, variant, chosen) in Self.pages {
            let page = "\(interface), \(variant), \(chosen) chosen"
            let offered = try #require(report.list("OFFERED", interface, variant, chosen), "\(page): no choices told: \(report)")
            let cards = try #require(report.list("CARDS", interface, variant, chosen), "\(page): no cards told: \(report)")
            #expect(cards == offered, "\(page): the cards are \(cards), the choices offered \(offered)")
            #expect(cards.count == Set(cards).count, "\(page): a card twice: \(cards)")
            #expect(cards.filter { $0 == chosen }.count == 1, "\(page): the chosen AI must have one highlighted card")
            #expect(Set(cards).isSuperset(of: Self.alwaysOffered), "\(page): no card for \(Set(Self.alwaysOffered).subtracting(cards).sorted())")
            #expect(Set(cards).isSubset(of: Self.choices), "\(page): cards for \(Set(cards).subtracting(Self.choices).sorted())")
            let apple = AIChoice.provider(.apple).id
            #expect(cards.contains(apple) == (Self.appleOffered[variant] == true || chosen == apple), "\(page): Apple's card: \(cards)")
            #expect(cards == Self.choices.filter { cards.contains($0) }, "\(page): the cards' order: \(cards)")
            let groups = try #require(report.list("GROUPS", interface, variant, chosen), "\(page): no groups told: \(report)")
            #expect(groups == AIChoice.Group.allCases.map(\.rawValue).filter { groups.contains($0) }, "\(page): the groups' order: \(groups)")
            var grouped: [String] = []
            for group in groups {
                let under = try #require(report.list("GROUP", interface, variant, chosen, group), "\(page): \(group) has no cards: \(report)")
                #expect(!under.isEmpty, "\(page): \(group) is shown with no card")
                for card in under {
                    #expect(AIChoice(id: card)?.group.rawValue == group, "\(page): \(card) is under \(group)")
                }
                grouped += under
            }
            #expect(grouped == cards, "\(page): the groups hold \(grouped), the cards are \(cards)")
        }
    }

    @Test func onlyChosenCardIsInUseForEachAIChosenInTurn() throws {
        let report = try Settings121Child.report.get()
        for (interface, variant, chosen) in Self.pages {
            let page = "\(interface), \(variant), \(chosen) chosen"
            let cards = try #require(report.list("CARDS", interface, variant, chosen), "\(page): no cards told: \(report)")
            let inUse = cards.filter { report.value("TONE", interface, variant, chosen, $0) == "inUse" }
            #expect(inUse == [chosen], "\(page): cards in use are \(inUse)")
            let says = cards.filter { report.value("TEXT", interface, variant, chosen, $0) == Self.inUse[interface] }
            #expect(says == [chosen], "\(page): cards saying \(Self.inUse[interface] ?? "?") are \(says)")
        }
    }

    @Test func everyUnchosenCardSaysItsStatusInSecondary() throws {
        let report = try Settings121Child.report.get()
        for (interface, variant, chosen) in Self.pages {
            let page = "\(interface), \(variant), \(chosen) chosen"
            let cards = try #require(report.list("CARDS", interface, variant, chosen), "\(page): no cards told: \(report)")
            var problems = 0
            for card in cards where card != chosen {
                let tone = report.value("TONE", interface, variant, chosen, card)
                #expect(tone == "secondary", "\(page): \(card)'s caption is \(tone ?? "not told")")
                let status = try #require(report.value("STATUSTEXT", interface, variant, chosen, card), "\(page): \(card)'s status not told")
                #expect(!status.isEmpty, "\(page): \(card) has no status to say")
                #expect(report.value("TEXT", interface, variant, chosen, card) == status,
                        "\(page): \(card) says \(report.value("TEXT", interface, variant, chosen, card) ?? "nothing"), its status \(status)")
                if report.value("STATUSPROBLEM", interface, variant, chosen, card) == "1" { problems += 1 }
            }
            if variant == "unset" { #expect(problems >= cards.count - 1, "\(page): only \(problems) of \(cards.count) cards have a problem") }
        }
    }

    @Test func everyKindOfStatusIsSecondaryOnAnUnchosenCard() throws {
        let report = try Settings121Child.report.get()
        for interface in Self.interfaces {
            for kind in Self.statuses {
                let status = try #require(report.value("KINDSTATUS", interface, kind), "\(interface), \(kind): not told: \(report)")
                #expect(!status.isEmpty, "\(interface): \(kind) has no text")
                #expect(report.value("KINDPROBLEM", interface, kind) == (Self.problems.contains(kind) ? "1" : "0"),
                        "\(interface): \(kind) a problem: \(report.value("KINDPROBLEM", interface, kind) ?? "?")")
                #expect(report.value("KINDTONE", interface, kind, "unchosen") == "secondary",
                        "\(interface): \(kind), not chosen, is \(report.value("KINDTONE", interface, kind, "unchosen") ?? "not told")")
                #expect(report.value("KINDTEXT", interface, kind, "unchosen") == status,
                        "\(interface): \(kind), not chosen, says \(report.value("KINDTEXT", interface, kind, "unchosen") ?? "nothing"), not \(status)")
                #expect(report.value("KINDTONE", interface, kind, "chosen") == "inUse",
                        "\(interface): \(kind), chosen, is \(report.value("KINDTONE", interface, kind, "chosen") ?? "not told")")
                #expect(report.value("KINDTEXT", interface, kind, "chosen") == Self.inUse[interface],
                        "\(interface): \(kind), chosen, says \(report.value("KINDTEXT", interface, kind, "chosen") ?? "nothing")")
            }
            for (kind, text) in Self.problemTexts {
                #expect(report.value("KINDTEXT", interface, kind, "unchosen") == (interface == "zh" ? text.zh : text.en),
                        "\(interface): \(kind) says \(report.value("KINDTEXT", interface, kind, "unchosen") ?? "nothing")")
            }
        }
    }

    @Test func aClickOnACardChoosesIt() throws {
        let report = try Settings121Child.report.get()
        for choice in Self.choices {
            #expect(report.value("PICKED", choice) == choice, "\(choice) picked, the AI is \(report.value("PICKED", choice) ?? "not told"): \(report)")
            #expect(report.list("PICKEDINUSE", choice) == [choice], "\(choice) picked, in use: \(report.list("PICKEDINUSE", choice) ?? [])")
        }
    }

    @Test func theSearchsAITermsLandOnTheAIPage() throws {
        let report = try Settings121Child.report.get()
        for interface in Self.interfaces {
            for term in ["kiro", "bedrock", "订阅"] {
                let found = try #require(report.list("FOUND", interface, term), "\(interface): \(term) not searched: \(report)")
                #expect(found.contains { $0.hasSuffix(":ai") }, "\(interface): \"\(term)\" finds \(found), nothing on the AI page")
            }
        }
    }

    @Test func theChosenRowOffersChangeAgain() throws {
        let sources = Settings121Child.repository.appendingPathComponent("Sources/AllInOneIME")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty, "no sources in \(sources.path)")
        let code = try files.map { file in
            let code = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
                .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
                .joined(separator: "\n")
            return code
        }.joined(separator: "\n")
        let row = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "struct AIChosenRow", in: code), "no AIChosenRow"))
        for label in ["Button(tr(\"更换\", \"Change\")", "tr(\"更换 AI\", \"Change the AI\")", "choice.name", "status.text"] {
            #expect(row.contains(label), "The collapsed row has no \(label): \(row)")
        }
        for old in ["更换 ▾", "Change ▾"] { #expect(!code.contains(old), "The collapsed row still says \(old)") }
    }
}

enum Settings121Child {
    struct Report: CustomStringConvertible {
        var values: [String: String]
        var status: Int32
        var output: String
        func value(_ tag: String, _ keys: String...) -> String? { values[([tag] + keys).joined(separator: "\t")] }
        func list(_ tag: String, _ keys: String...) -> [String]? {
            values[([tag] + keys).joined(separator: "\t")].map { $0.split(separator: ",").map(String.init) }
        }
        var description: String {
            let lines = output.split(separator: "\n")
            let failures = lines.filter { $0.hasPrefix("FAIL") }
            return "(the child exited \(status)):\n" + (failures.isEmpty ? lines.prefix(12) : failures.prefix(12)).joined(separator: "\n")
        }
    }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }
    static let report: Result<Report, Error> = Result { try run(Settings121MacTests.interfaces) }

    static func run(_ interfaces: [String]) throws -> Report {
        let executable = try compiled.get()
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("settings121-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        let result = try command(executable, interfaces, environment: ["CFFIXED_USER_HOME": home.path, "HOME": home.path],
                                 timeout: 120)
        var values: [String: String] = [:]
        for line in result.output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count >= 2, let tag = fields.first, tag == tag.uppercased(), tag != "FAIL" else { continue }
            values[fields.dropLast().joined(separator: "\t")] = fields.last
        }
        if result.status != 0 { throw Failure(description: "the child failed (\(result.status)):\n\(result.output.suffix(4000))") }
        return Report(values: values, status: result.status, output: result.output)
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("settings121-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + Settings121Harness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("settings121")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
            executable: executable,
            timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }

    private static func command(_ executable: URL, _ arguments: [String], environment: [String: String] = [:],
                                timeout: TimeInterval) throws -> (status: Int32, output: String) {
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("settings121-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: log)
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure(description: "timed out: \(executable.lastPathComponent) \(arguments.first ?? "")\n"
                          + ((try? String(contentsOf: log, encoding: .utf8)) ?? ""))
        }
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }
}

private enum Settings121Harness {
    static let swift = #"""

// MARK: - Settings121MacTests' child (in place of main.swift's dispatch)

// Never the user's keychain: an in-memory one, and the settings look up no keys (as the self-test has it).
Platform.current.secrets = .inMemory()
MainActor.assumeIsolated { SettingsModel.looksUpKeys = false }

MainActor.assumeIsolated {
    // Never the user's config: the test's home.
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    func name(_ tone: AIChoiceCard.Tone) -> String { tone == .inUse ? "inUse" : tone == .secondary ? "secondary" : "other" }
    func ids(_ choices: [AIChoice]) -> String { choices.map(\.id).joined(separator: ",") }

    // Every kind of status a card may say.
    let statuses: [(String, AIStatus)] = [
        ("unknown", .unknown), ("signedIn", .signedIn), ("signedOut", .signedOut),
        ("notInstalled", .notInstalled(program: "kiro-cli")), ("cannotStart", .cannotStart),
        ("keySaved", .key(.saved(ending: "MPLE"))), ("keyShell", .key(.shell("EXAMPLE_API_KEY"))), ("keyMissing", .key(.missing)),
        ("keyLoading", .key(.loading)),
        ("aws", .aws(profile: "default", region: "us-west-2")), ("noAWSProfile", .noAWSProfile("work")),
        ("noAWSCredentials", .noAWSCredentials("work")),
        ("appleAvailable", .apple(.available)), ("appleUnsupportedSystem", .apple(.unsupportedSystem)),
        ("appleDeviceNotEligible", .apple(.deviceNotEligible)), ("appleNotEnabled", .apple(.appleIntelligenceNotEnabled)),
        ("appleModelNotReady", .apple(.modelNotReady)),
    ]
    // What the Mac has: nothing set up (a fresh install's cards), everything set up, nothing looked at yet.
    let keyed: [Provider] = [.anthropic, .gemini, .openai]
    let macs: [(String, AIFacts)] = [
        ("unset", AIFacts(sessions: [.claude: .signedOut, .codex: .notInstalled, .antigravity: .cannotStart, .kiro: .notInstalled],
                          keys: Dictionary(uniqueKeysWithValues: keyed.map { ($0, KeyState.missing) }),
                          hostedSignedIn: false, awsProfiles: [], apple: .appleIntelligenceNotEnabled)),
        ("setUp", AIFacts(sessions: Dictionary(uniqueKeysWithValues: SessionAgent.allCases.map { ($0, ClaudeSession.Availability.ready) }),
                          keys: Dictionary(uniqueKeysWithValues: keyed.map { ($0, KeyState.saved(ending: "MPLE")) }),
                          hostedSignedIn: true,
                          awsProfiles: [AWSProfileSummary(name: Config.default.awsProfile, region: "us-west-2", kind: .staticKeys)],
                          apple: .unsupportedSystem)),
        ("checking", AIFacts(sessions: [:], keys: [:], hostedSignedIn: false, awsProfiles: nil, apple: .available)),
    ]

    for interface in arguments {
        UIText.choice = interface
        for (kind, status) in statuses {
            print("KINDSTATUS\t\(interface)\t\(kind)\t\(status.text)")
            print("KINDPROBLEM\t\(interface)\t\(kind)\t\(status.isProblem ? 1 : 0)")
            for chosen in [false, true] {
                let caption = AIChoiceCard.caption(status, chosen: chosen)
                print("KINDTONE\t\(interface)\t\(kind)\t\(chosen ? "chosen" : "unchosen")\t\(name(caption.tone))")
                print("KINDTEXT\t\(interface)\t\(kind)\t\(chosen ? "chosen" : "unchosen")\t\(caption.text)")
            }
        }
        for (variant, facts) in macs {
            for chosen in AIChoice.all {
                var config = Config.default
                config.uiLanguage = interface
                config.ai = chosen
                let page = "\(interface)\t\(variant)\t\(chosen.id)"
                // The page's cards: the grid, with the choices offered (as the page makes it).
                let offered = AIChoice.groups(apple: facts.apple, keeping: chosen)
                let grid = AIChoicesGrid(chosen: config.ai, groups: offered, status: { facts.status($0, config: config) }, pick: { _ in }, cancel: {})
                print("OFFERED\t\(page)\t\(ids(offered.flatMap(\.choices)))")
                print("CARDS\t\(page)\t\(ids(grid.groups.flatMap(\.choices)))")
                print("GROUPS\t\(page)\t\(grid.groups.map(\.group.rawValue).joined(separator: ","))")
                for entry in grid.groups {
                    print("GROUP\t\(page)\t\(entry.group.rawValue)\t\(ids(entry.choices))")
                    for card in entry.choices {
                        let status = grid.status(card)
                        let caption = AIChoiceCard.caption(status, chosen: card == grid.chosen)
                        print("TONE\t\(page)\t\(card.id)\t\(name(caption.tone))")
                        print("TEXT\t\(page)\t\(card.id)\t\(caption.text)")
                        print("STATUSTEXT\t\(page)\t\(card.id)\t\(status.text)")
                        print("STATUSPROBLEM\t\(page)\t\(card.id)\t\(status.isProblem ? 1 : 0)")
                    }
                }
            }
        }
        // As the sidebar searches (SettingsWindow: what is typed in its search field, with the window's config): a fresh
        // install, Chinese and English as inputs, AllInOneIME Cloud chosen.
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.ai = .provider(.hosted)
        config.uiLanguage = interface
        for term in ["kiro", "bedrock", "订阅"] {
            let found = SettingsSpot.search(term, trigger: config.commandTrigger, config: config)
            print("FOUND\t\(interface)\t\(term)\t\(found.map { $0.rawValue + ":" + $0.page.rawValue }.joined(separator: ","))")
        }
    }

    // A click on a card: its pick is `SettingsModel.choose` (a model that writes nothing, in the test's home).
    UIText.choice = "en"
    let model = SettingsModel(persists: false)
    for choice in AIChoice.all {
        let facts = model.aiFacts
        let grid = AIChoicesGrid(chosen: model.config.ai, groups: AIChoice.groups(apple: facts.apple, keeping: choice),
                                 status: { facts.status($0, config: model.config) }, pick: { model.choose($0) }, cancel: {})
        grid.pick(choice)
        print("PICKED\t\(choice.id)\t\(model.config.ai.id)")
        // The cards as the page shows them now.
        let now = model.config.ai
        let inUse = AIChoice.groups(apple: facts.apple, keeping: now).flatMap(\.choices).filter { card in
            AIChoiceCard.caption(model.aiFacts.status(card, config: model.config), chosen: card == now).tone == .inUse
        }
        print("PICKEDINUSE\t\(choice.id)\t\(ids(inUse))")
    }
    fflush(stdout)
}
exit(0)
"""#
}
