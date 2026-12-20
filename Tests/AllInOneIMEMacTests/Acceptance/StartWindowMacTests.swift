import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized)
struct StartWindowMacTests {
    typealias Child = StartWindowChild

    static let ours = "com.allinoneime.inputmethod.AllInOneIME"
    static let others = ["com.apple.keylayout.ABC", "com.apple.keylayout.US", "com.apple.inputmethod.SCIM.ITABC",
                         "com.allinoneime.inputmethod", "com.allinoneime.inputmethod.AllInOneIME.Pinyin",
                         "com.allinoneime.inputmethod.AllInOneIME_Connection", "com.example.inputmethod.AllInOneIME"]

    static let examples = ["200*15%", "明天下午三点开会", "safari"]

    @Test func theStartBeginsAtStepOne() throws {
        let scripts = [Child.Script(Self.ours, [])] + ([nil] + Self.others).map { Child.Script(Self.ours, [.start($0)]) }
        let report = try Child.run(scripts)
        for script in scripts {
            let steps = try #require(report.steps(script), "\(script): \(report)")
            #expect(steps.allSatisfy { $0 == 1 }, "\(script): steps \(steps)")
        }
    }

    @Test func ourInputSourceMovesStepOneToStepTwo() throws {
        let script = Child.Script(Self.ours, [.start("com.apple.keylayout.ABC"), .source(Self.ours)])
        let report = try Child.run([script])
        #expect(report.steps(script) == [1, 1, 2], "\(script): \(report)")
    }

    @Test func noOtherInputSourceMovesStepOne() throws {
        let alone = ([nil] + Self.others).map { Child.Script(Self.ours, [.start(nil), .source($0)]) }
        let inARow = Child.Script(Self.ours, [.start(nil)] + ([nil] + Self.others).map { .source($0) } + [.source(Self.ours)])
        let report = try Child.run(alone + [inARow])
        for script in alone {
            #expect(report.steps(script) == [1, 1, 1], "\(script): \(report.steps(script) ?? [])")
        }
        let steps = try #require(report.steps(inARow), "\(inARow): \(report)")
        #expect(steps.dropLast().allSatisfy { $0 == 1 } && steps.last == 2, "\(inARow): steps \(steps)")
    }

    @Test func theSourceIDIsTheOneTheModelWasGiven() throws {
        let given = "com.example.inputmethod.Given"
        let script = Child.Script(given, [.start(nil), .source(Self.ours), .source(given)])
        let already = Child.Script(given, [.start(Self.ours)])
        let report = try Child.run([script, already])
        #expect(report.steps(script) == [1, 1, 1, 2], "\(script): \(report)")
        #expect(report.steps(already) == [1, 1], "\(already): \(report)")
    }

    @Test func theStartBeginsAtStepTwoWhenOurInputSourceIsSelectedAlready() throws {
        let script = Child.Script(Self.ours, [.start(Self.ours)])
        let report = try Child.run([script])
        #expect(report.steps(script) == [1, 2], "\(script): \(report)")
    }

    @Test func aChangeOfInputSourceDoesNothingPastStepOne() throws {
        let changes: [Child.Step] = [.source("com.apple.keylayout.ABC"), .source(nil), .source(Self.ours)]
        let atTwo = Child.Script(Self.ours, [.start(Self.ours)] + changes)
        let atThree = Child.Script(Self.ours, [.start(Self.ours), .permissionsDone] + changes)
        let atFour = Child.Script(Self.ours, [.start(Self.ours), .permissionsDone, .later] + changes)
        let report = try Child.run([atTwo, atThree, atFour])
        #expect(report.steps(atTwo) == [1, 2, 2, 2, 2], "\(atTwo): \(report)")
        #expect(report.steps(atThree) == [1, 2, 3, 3, 3, 3], "\(atThree): \(report)")
        #expect(report.steps(atFour) == [1, 2, 3, 4, 4, 4, 4], "\(atFour): \(report)")
    }

    @Test func signingInOrLaterMovesStepThreeToStepFour() throws {
        var scripts: [Child.Script] = []
        for move in [Child.Step.signedIn, .later] {
            scripts.append(Child.Script(Self.ours, [.start(Self.ours), .permissionsDone, move]))
            scripts.append(Child.Script(Self.ours, [.start(nil), .source(Self.ours), .permissionsDone, move]))
        }
        let report = try Child.run(scripts)
        for script in scripts {
            let steps = try #require(report.steps(script), "\(script): \(report)")
            #expect(steps.dropLast().last == 3 && steps.last == 4, "\(script): steps \(steps)")
        }
    }

    @Test func signingInAndLaterDoNothingAtStepOneTwoOrFour() throws {
        let atOne = Child.Script(Self.ours, [.start(nil), .signedIn, .later, .signedIn, .source(Self.ours)])
        let atTwo = Child.Script(Self.ours, [.start(Self.ours), .signedIn, .later, .signedIn])
        let atFour = Child.Script(Self.ours, [.start(Self.ours), .permissionsDone, .signedIn, .signedIn, .later, .signedIn])
        let report = try Child.run([atOne, atTwo, atFour])
        #expect(report.steps(atOne) == [1, 1, 1, 1, 1, 2], "\(atOne): \(report)")
        #expect(report.steps(atTwo) == [1, 2, 2, 2, 2], "\(atTwo): \(report)")
        #expect(report.steps(atFour) == [1, 2, 3, 4, 4, 4, 4], "\(atFour): \(report)")
    }

    @Test func theStartShowsUntilItIsMarkedSeen() throws {
        let script = Child.Script(Self.ours, [.markSeen])
        let report = try Child.run([script], facts: true)
        #expect(report.value("SEENKEY") == "startSeen", "\(report)")
        #expect(report.shows(script) == [true, false], "\(script): \(report)")
        #expect(report.value("KEPT", script.argument) == "1", "nothing kept under the key: \(report)")
    }

    @Test func closingAtAnyStepMarksTheStartSeen() throws {
        let scripts = [Child.Script(Self.ours, [.start(nil), .close]),
                       Child.Script(Self.ours, [.start(nil), .source(Self.ours), .close]),
                       Child.Script(Self.ours, [.start(Self.ours), .permissionsDone, .close]),
                       Child.Script(Self.ours, [.start(Self.ours), .permissionsDone, .signedIn, .close]),
                       Child.Script(Self.ours, [.start(nil), .source(Self.ours), .permissionsDone, .later, .close, .close])]
        let report = try Child.run(scripts)
        for script in scripts {
            let shows = try #require(report.shows(script), "\(script): \(report)")
            let closed = try #require(script.steps.firstIndex(of: .close))
            #expect(shows.prefix(closed + 1).allSatisfy { $0 }, "\(script): seen before it was closed: \(shows)")
            #expect(shows.dropFirst(closed + 1).allSatisfy { !$0 }, "\(script): still shown after close(): \(shows)")
            #expect(report.value("KEPT", script.argument) == "1", "\(script): nothing kept under the key: \(report)")
        }
    }

    @Test func closingMarksOnlyTheDefaultsTheModelWasGiven() throws {
        let script = Child.Script(Self.ours, [.start(Self.ours), .permissionsDone, .later, .close])
        let report = try Child.run([script])
        #expect(report.shows(script)?.last == false, "\(script): \(report)")
        #expect(report.value("ELSEWHERE", script.argument) == "1", "another suite was marked seen: \(report)")
        #expect(report.value("STANDARD", script.argument) == "1", "the process's own defaults were marked seen: \(report)")
    }

    @Test func theExamplesAreASumATimeAndAnApp() throws {
        let report = try Child.run([], facts: true)
        #expect(report.value("EXAMPLES") == String(Self.examples.count), "\(report)")
        for (index, example) in Self.examples.enumerated() {
            #expect(report.value("EXAMPLE", String(index)) == example, "example \(index + 1): \(report)")
        }
    }

    @Test func theFieldIsPrefilledWithTheMagicKey() throws {
        let report = try Child.run([], fields: ["@", "~"].map { Child.Field($0, nil) })
        #expect(report.field("@", nil) == "@", "\(report)")
        #expect(report.field("~", nil) == "~", "\(report)")
    }

    @Test func anExampleFillsInItsTextAfterTheMagicKey() throws {
        let triggers = ["@", "~"]
        let report = try Child.run([], fields: triggers.flatMap { trigger in Self.examples.map { Child.Field(trigger, $0) } })
        #expect(report.field("@", "200*15%") == "@200*15%", "\(report)")
        for trigger in triggers {
            for example in Self.examples {
                #expect(report.field(trigger, example) == trigger + example, "\(trigger) \(example): \(report)")
            }
        }
    }

    @Test func theInstallerOpensTheStartOnAFreshInstallAndSettingsOnAnUpdate() throws {
        let report = try StartInstallerChild.run(interface: "en", triggers: [])
        #expect(report.value("ARGS", "fresh") == "1:--start", "a fresh install: \(report)")
        #expect(report.value("ARGS", "update") == "0:", "an update: \(report)")
    }

    @Test func theInstallersTextNamesTheMagicKeyAndNoCommand() throws {
        let triggers = ["@", "~"]
        for (interface, probe) in [("en", "Cancel"), ("zh", "取消")] {
            let report = try StartInstallerChild.run(interface: interface, triggers: triggers)
            try #require(report.value("PROBE") == probe, "the installer isn't in \(interface): \(report)")
            for trigger in triggers {
                let text = try #require(report.details(trigger), "\(interface), \(trigger): no text: \(report)")
                #expect(!text.isEmpty, "\(interface), \(trigger): no text")
                #expect(text.range(of: "improve", options: .caseInsensitive) == nil, "\(interface), \(trigger): names improve: \(text)")
                #expect(text.contains(trigger), "\(interface), \(trigger): no magic key in: \(text)")
                if trigger != "@" { #expect(!text.contains("@"), "\(interface), \(trigger): says @: \(text)") }
                for command in Command.builtins {
                    #expect(text.range(of: trigger + command.name, options: .caseInsensitive) == nil,
                            "\(interface), \(trigger): names \(trigger)\(command.name): \(text)")
                }
                let han = text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
                #expect(han == (interface == "zh"), "\(interface), \(trigger): not in the interface language: \(text)")
            }
        }
    }
}

enum StartWindowChild {
    enum Step: Hashable, CustomStringConvertible, Sendable {
        case start(String?), source(String?), permissionsDone, signedIn, later, close, markSeen

        var description: String {
            switch self {
            case let .start(id): return "start=" + (id ?? "nil")
            case let .source(id): return "source=" + (id ?? "nil")
            case .permissionsDone: return "permissionsDone"
            case .signedIn: return "signedIn"
            case .later: return "later"
            case .close: return "close"
            case .markSeen: return "markSeen"
            }
        }
    }

    struct Script: Hashable, CustomStringConvertible, Sendable {
        var ours: String
        var steps: [Step]
        init(_ ours: String, _ steps: [Step]) { (self.ours, self.steps) = (ours, steps) }
        var argument: String { "script " + ours + " " + steps.map(\.description).joined(separator: " ") }
        var description: String { argument }
    }

    struct Field: Hashable, Sendable {
        var trigger: String
        var example: String?
        init(_ trigger: String, _ example: String?) { (self.trigger, self.example) = (trigger, example) }
        var argument: String { "field\t" + trigger + "\t" + (example ?? StartWindowChild.none) }
    }

    static let none = "<none>"

    struct Report: CustomStringConvertible {
        var values: [String: String]
        var status: Int32
        var output: String
        func value(_ tag: String, _ keys: String...) -> String? { values[([tag] + keys).joined(separator: "\t")] }
        func steps(_ script: Script) -> [Int]? {
            value("STEPS", script.argument).map { $0.split(separator: ",").compactMap { Int($0) } }
        }
        func shows(_ script: Script) -> [Bool]? {
            value("SHOWS", script.argument).map { $0.split(separator: ",").map { $0 == "1" } }
        }
        func field(_ trigger: String, _ example: String?) -> String? { value("FIELD", trigger, example ?? StartWindowChild.none) }
        var description: String { "(the child exited \(status)):\n\(output)" }
    }

    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ scripts: [Script], fields: [Field] = [], facts: Bool = false) throws -> Report {
        let executable = try compiled.get()
        let arguments = (facts ? ["facts"] : []) + scripts.map(\.argument) + fields.map(\.argument)
        let result = try StartChildProcess.run(executable, arguments, timeout: 60)
        let report = Report(values: StartChildProcess.values(result.output), status: result.status, output: result.output)
        if result.status != 0 { throw Failure(description: "the child failed \(report)") }
        return report
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("start122-child-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `\(dispatch.dropFirst().dropLast())`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + StartWindowHarness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("start122")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else { throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(swift.output)") }
        return executable
    }
}

private enum StartWindowHarness {
    static let swift = #"""

// MARK: - StartWindowMacTests' child (in place of main.swift's dispatch)

MainActor.assumeIsolated {
    // Never the user's defaults: the test's home.
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.path
        .hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the home isn't the test's: \(NSHomeDirectory())")
        exit(3)
    }
    func id(_ text: Substring) -> String? { text == "nil" ? nil : String(text) }
    // A suite named by a path is kept in that file: in the test's home, not in the user's Preferences.
    func freshDefaults() -> UserDefaults? {
        UserDefaults(suiteName: URL(fileURLWithPath: home).appendingPathComponent("start122-" + UUID().uuidString).path)
    }
    for argument in arguments {
        if argument == "facts" {
            print("EXAMPLES\t\(StartModel.examples.count)")
            for (index, example) in StartModel.examples.enumerated() { print("EXAMPLE\t\(index)\t\(example)") }
            print("SEENKEY\t\(StartWindow.seenKey)")
        } else if argument.hasPrefix("field\t") {
            let parts = argument.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 3 else {
                print("FAIL usage: field<tab>TRIGGER<tab>EXAMPLE, not \(argument)")
                exit(2)
            }
            let text = StartModel.fieldText(trigger: parts[1], example: parts[2] == "<none>" ? nil : parts[2])
            print("FIELD\t\(parts[1])\t\(parts[2])\t\(text)")
        } else if argument.hasPrefix("script ") {
            let words = argument.split(separator: " ")
            guard words.count >= 2, let defaults = freshDefaults(), let elsewhere = freshDefaults() else {
                print("FAIL usage: script OURS STEP…, not \(argument)")
                exit(2)
            }
            let model = StartModel(defaults: defaults, ourSourceID: String(words[1]))
            var steps = [model.step]
            var shows = [StartWindow.shouldShow(defaults)]
            for word in words.dropFirst(2) {
                switch word {
                case "permissionsDone": model.permissionsDone()
                case "signedIn": model.signedIn()
                case "later": model.later()
                case "close": model.close()
                case "markSeen": StartWindow.markSeen(defaults)
                case _ where word.hasPrefix("start="): model.start(currentSourceID: id(word.dropFirst("start=".count)))
                case _ where word.hasPrefix("source="): model.inputSourceChanged(to: id(word.dropFirst("source=".count)))
                default:
                    print("FAIL no step \(word)")
                    exit(2)
                }
                steps.append(model.step)
                shows.append(StartWindow.shouldShow(defaults))
            }
            print("STEPS\t\(argument)\t\(steps.map(String.init).joined(separator: ","))")
            print("SHOWS\t\(argument)\t\(shows.map { $0 ? "1" : "0" }.joined(separator: ","))")
            print("KEPT\t\(argument)\t\(defaults.object(forKey: StartWindow.seenKey) == nil ? 0 : 1)")
            print("ELSEWHERE\t\(argument)\t\(StartWindow.shouldShow(elsewhere) ? 1 : 0)")
            print("STANDARD\t\(argument)\t\(StartWindow.shouldShow(UserDefaults.standard) ? 1 : 0)")
            // Told above if it was marked; not left in the child's own defaults then.
            if UserDefaults.standard.object(forKey: StartWindow.seenKey) != nil {
                UserDefaults.standard.removeObject(forKey: StartWindow.seenKey)
            }
        } else {
            print("FAIL no such question: \(argument)")
            exit(2)
        }
    }
    fflush(stdout)
}
exit(0)
"""#
}

enum StartInstallerChild {
    struct Report: CustomStringConvertible {
        var values: [String: String]
        var status: Int32
        var output: String
        func value(_ tag: String, _ keys: String...) -> String? { values[([tag] + keys).joined(separator: "\t")] }
        func details(_ trigger: String) -> String? {
            value("DETAILS", trigger).flatMap { Data(base64Encoded: $0) }.map { String(decoding: $0, as: UTF8.self) }
        }
        var description: String {
            let told = values.keys.filter { $0.hasPrefix("DETAILS\t") }.sorted().map { key in
                key + "\t" + (details(String(key.dropFirst("DETAILS\t".count))) ?? "?")
            }
            return "(the child exited \(status)):\n\(output)\n\(told.joined(separator: "\n"))"
        }
    }

    static let repository = StartWindowChild.repository
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(interface: String, triggers: [String]) throws -> Report {
        let executable = try compiled.get()
        let result = try StartChildProcess.run(executable, triggers, timeout: 60) { home in
            let folder = home.appendingPathComponent(".config/allinoneime", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("{\"uiLanguage\": \"\(interface)\"}".utf8).write(to: folder.appendingPathComponent("config.json"))
        }
        let report = Report(values: StartChildProcess.values(result.output), status: result.status, output: result.output)
        if result.status != 0 { throw StartWindowChild.Failure(description: "the installer's child failed \(report)") }
        return report
    }

    static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("start122-installer-\(UUID().uuidString)")
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIMEInstaller")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        guard let cut = main.range(of: "\n// MARK: Start\n", options: .backwards)
                ?? main.range(of: "\nswitch CommandLine.arguments", options: .backwards) else {
            throw StartWindowChild.Failure(description: "the installer's main.swift: no `// MARK: Start` nor `switch CommandLine.arguments`")
        }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.lowerBound]) + "\n" + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("start122-installer")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            throw StartWindowChild.Failure(description: "compiling Sources/AllInOneIMEInstaller with the harness:\n\(swift.output)")
        }
        return executable
    }

    static let harness = #"""

// MARK: - StartWindowMacTests' child (in place of the installer's start)

print("PROBE\t" + tr("取消", "Cancel"))
for (name, fresh) in [("fresh", true), ("update", false)] {
    let arguments = Installer.settingsAppArguments(fresh: fresh)
    print("ARGS\t\(name)\t\(arguments.count):\(arguments.joined(separator: ","))")
}
for trigger in CommandLine.arguments.dropFirst() {
    print("DETAILS\t\(trigger)\t" + Data(Installer.installedDetails(trigger: trigger).utf8).base64EncodedString())
}
fflush(stdout)
exit(0)
"""#
}

enum StartChildProcess {
    static func values(_ output: String) -> [String: String] {
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count >= 2, let tag = fields.first, tag == tag.uppercased(), tag != "FAIL" else { continue }
            values[fields.dropLast().joined(separator: "\t")] = fields.last
        }
        return values
    }

    static func run(_ executable: URL, _ arguments: [String], timeout: TimeInterval,
                    prepare: (URL) throws -> Void = { _ in }) throws -> (status: Int32, output: String) {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appendingPathComponent("start122-home-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: home) }
        try prepare(home)
        let log = fm.temporaryDirectory.appendingPathComponent("start122-\(UUID().uuidString).log")
        fm.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer {
            try? handle.close()
            try? fm.removeItem(at: log)
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = StartWindowChild.repository
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.5)
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw StartWindowChild.Failure(description: "timed out: \(executable.lastPathComponent) \(arguments.first ?? "")\n"
                                           + ((try? String(contentsOf: log, encoding: .utf8)) ?? ""))
        }
        return (process.terminationStatus, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }
}
