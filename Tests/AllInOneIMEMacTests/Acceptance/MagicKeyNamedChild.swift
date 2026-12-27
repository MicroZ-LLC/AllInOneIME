import AllInOneIMECore
import Foundation

enum MagicKeyNamed {
    struct Failure: Error, CustomStringConvertible { let description: String }

    struct Case: Hashable, CustomStringConvertible, Sendable {
        var name: String
        var stored: String
        var chord: KeyShortcut?
        var prefix: String { chord == nil ? stored : "" }
        var description: String { name }
        func key(_ language: String) -> String { chord.map { MagicChord.name($0, language: language) } ?? stored }
    }

    static let commandSpace = KeyShortcut(keyCode: 0x31, modifiers: .command, name: "⌘Space")
    static let controlF5 = KeyShortcut(keyCode: 0x60, modifiers: .control, name: "⌃F5")
    static let chords = [Case(name: "commandSpaceOverAt", stored: "@", chord: commandSpace),
                         Case(name: "commandSpaceOverTilde", stored: "~", chord: commandSpace),
                         Case(name: "controlF5OverTilde", stored: "~", chord: controlF5)]
    static let symbols = [Case(name: "at", stored: "@"), Case(name: "tilde", stored: "~"), Case(name: "hash", stored: "#")]

    static let repository = ReviewUI076AppChild.repository
    static let appCatalog = repository.appendingPathComponent("Resources/Localizable.xcstrings")

    static let tables: Result<[String: [String: String]], Error> = Result {
        var tables: [String: [String: String]] = [:]
        for url in [CoreCheckout.catalog, appCatalog] {
            for (language, entries) in try StringCatalog.tables(from: Data(contentsOf: url)) {
                tables[language, default: [:]].merge(entries) { $1 }
            }
        }
        return tables
    }

    static func languages() throws -> [String] {
        ["en", "zh-Hans"] + (try tables.get()).keys.filter { !["en", "zh-Hans"].contains($0) }.sorted()
    }

    static func text(_ chinese: String, _ english: String, in language: String) throws -> String {
        switch language {
        case "en": return english
        case "zh-Hans": return chinese
        default:
            guard let value = try tables.get()[language]?[english] else { throw Failure(description: "\(language) has no \(english)") }
            return value
        }
    }

    static func arguments(_ cases: [Case]) throws -> [String] {
        try [CoreCheckout.catalog.path, appCatalog.path] + cases.map { item in
            let chord = try item.chord.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) } ?? ""
            return [item.name, item.stored, chord].joined(separator: "\t")
        }
    }

    static let app: Result<[String: String], Error> = Result {
        try run(try compile("AllInOneIME", harness: MagicKeyNamedHarness.shared + MagicKeyNamedHarness.app + MagicKeyNamedStrokesHarness.swift,
                            until: "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"))
    }

    static let installer: Result<[String: String], Error> = Result {
        let executable = try compile("AllInOneIMEInstaller", harness: MagicKeyNamedHarness.shared + MagicKeyNamedInstallerHarness.swift,
                                     until: "\n// MARK: Start\n", or: "\nswitch CommandLine.arguments")
        for (language, entries) in try tables.get() {
            let folder = executable.deletingLastPathComponent().appendingPathComponent("\(language).lproj", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: entries, format: .xml, options: 0)
                .write(to: folder.appendingPathComponent("Localizable.strings"))
        }
        return try languages().reduce(into: [:]) { told, language in
            told.merge(try run(executable, language: language)) { $1 }
        }
    }

    static func compile(_ target: String, harness: String, until marker: String, or other: String? = nil) throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("magic-key-named-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/\(target)")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        guard let cut = main.range(of: marker, options: .backwards) ?? other.flatMap({ main.range(of: $0, options: .backwards) }) else {
            throw Failure(description: "\(target)/main.swift: no place for the harness")
        }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try ("import SwiftUI\n" + main[..<cut.lowerBound] + "\n" + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("magic-key-named")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others, executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }.joined(separator: "\n")
            throw Failure(description: "compiling Sources/\(target) with the harness:\n\(errors.isEmpty ? swift.output : errors)")
        }
        return executable
    }

    static func run(_ executable: URL, language: String = "en") throws -> [String: String] {
        let result = try ReviewUI076Process.run(executable, try arguments(chords + symbols), repository: repository, timeout: 120) { home in
            let folder = home.appendingPathComponent(".config/allinoneime", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(["uiLanguage": InterfaceLanguage.setting(for: language)]).write(to: folder.appendingPathComponent("config.json"))
        }
        guard result.status == 0 else { throw Failure(description: "the child failed (exit \(result.status)):\n\(result.output)") }
        return ReviewUI076Process.values(result.output)
    }
}

enum MagicKeyNamedHarness {
    static let shared = #"""

struct NamedCase {
    var name: String
    var stored: String
    var chord: KeyShortcut?
}

func emit(_ key: String, _ value: String) { print("KV\t\(key)\t" + Data(value.utf8).base64EncodedString()) }

func stop(_ why: String) -> Never {
    print("FAIL " + why)
    exit(3)
}

let given = Array(CommandLine.arguments.dropFirst())
let testHome = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
guard !testHome.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: testHome).standardizedFileURL.path) else {
    stop("the config file isn't in the test's home: \(Config.defaultURL.path)")
}
var catalogs: [String: [String: String]] = [:]
for path in given.prefix(2) {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), let tables = try? StringCatalog.tables(from: data) else { stop("no catalog at \(path)") }
    for (language, entries) in tables { catalogs[language, default: [:]].merge(entries) { $1 } }
}
UIText.useCatalog(catalogs, preferred: ["en"])
let namedCases: [NamedCase] = given.dropFirst(2).map { argument in
    let parts = argument.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
    guard parts.count == 3 else { stop("no case: \(argument)") }
    if parts[2].isEmpty { return NamedCase(name: parts[0], stored: parts[1], chord: nil) }
    guard let chord = try? JSONDecoder().decode(KeyShortcut.self, from: Data(parts[2].utf8)) else { stop("no combination: \(argument)") }
    return NamedCase(name: parts[0], stored: parts[1], chord: chord)
}
func speak(_ language: String) {
    UIText.choice = InterfaceLanguage.setting(for: language)
    if UIText.language != language { stop("\(language) isn't spoken: \(UIText.language)") }
}
emit("languages", UIText.shipped.joined(separator: ","))

"""#

    static let app = #"""

@MainActor
enum NamedChild {
    static func pump(_ seconds: TimeInterval = 0.1) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    static func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

    static func nodes(_ node: NSObject, depth: Int = 0) -> [NSObject] {
        guard depth < 40 else { return [node] }
        return [node] + ((ax(node, "accessibilityChildren") as? [NSObject]) ?? []).flatMap { nodes($0, depth: depth + 1) }
    }

    static func words(_ node: NSObject) -> [String] {
        ["accessibilityLabel", "accessibilityTitle", "accessibilityValue", "accessibilityHelp"]
            .compactMap { ax(node, $0) as? String }.filter { !$0.isEmpty }
    }

    static func show(_ key: String, _ view: some View, size: NSSize) {
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        pump()
        host.layoutSubtreeIfNeeded()
        tell(key, host)
    }

    static func tell(_ key: String, _ shown: NSObject) {
        let all = nodes(shown)
        emit(key + ".words", all.flatMap(words).joined(separator: "\n"))
        emit(key + ".buttons", all.filter { ax($0, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue }
            .map { words($0).first ?? "" }.joined(separator: "\n"))
    }

    static func write(_ item: NamedCase, _ language: String) -> (config: Config, url: URL) {
        let url = URL(fileURLWithPath: testHome).appendingPathComponent("config-\(UUID().uuidString).json")
        var config = Config.default
        (config.uiLanguage, config.commandTrigger, config.magicChord) = (InterfaceLanguage.setting(for: language), item.stored, item.chord)
        do { try config.write(to: url) } catch { stop("no config: \(error)") }
        Config.selfTestURL = url
        let read = LiveConfig.current
        guard read.commandTrigger == item.stored, read.magicChord?.keyCode == item.chord?.keyCode,
              read.magicChord?.modifiers == item.chord?.modifiers else { stop("the config of \(item.name) isn't kept: \(read.commandTrigger)") }
        return (read, url)
    }

    static func guide(_ key: String, _ url: URL) {
        let defaults = UserDefaults(suiteName: URL(fileURLWithPath: testHome).appendingPathComponent("defaults-\(UUID().uuidString)").path) ?? .standard
        let model = StartModel(defaults: defaults, ourSourceID: "ours")
        model.start(currentSourceID: "ours")
        model.permissionsDone()
        model.later()
        for allowed in [true, false] {
            model.windowBecameKey(trusted: allowed)
            show("\(key).guide.\(allowed ? "allowed" : "notAllowed")", StartView(model: model, settings: SettingsModel(configURL: url, persists: false)),
                 size: NSSize(width: 560, height: 440))
        }
    }

    static func panel(_ key: String) {
        let stand = PanelStandIns()
        (stand.reminders, stand.sessions) = ([], [])
        var sources = stand.sources
        sources.commandTrigger = DashboardSources.live.commandTrigger
        let panel = FloatingPanel(sources: sources)
        panel.checksOcclusion = false
        panel.prepareWindow = { ($0.alphaValue, $0.ignoresMouseEvents) = (0, true) }
        panel.visibleFrames = { [CGRect(x: 0, y: 0, width: 1440, height: 800)] }
        panel.show(below: CGRect(x: 1200, y: 800, width: 22, height: 24))
        let deadline = Date().addingTimeInterval(10)
        while panel.reminders != .list([]) || panel.tasks != .list([]), Date() < deadline { pump(0.01) }
        emit("\(key).panel.state", "\(panel.reminders == .list([]) && panel.tasks == .list([]) && panel.notes.isEmpty)")
        pump()
        guard let window = panel.window else { stop("\(key): the panel has no window") }
        tell("\(key).panel", window)
        panel.closeDropDown()
    }

    static func run() {
        NSApplication.shared.setActivationPolicy(.accessory)
        _ = NSApplication.shared.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
        for language in UIText.shipped {
            for item in namedCases {
                let key = "\(item.name).\(language)"
                let (config, url) = write(item, language)
                speak(language)
                guide(key, url)
                panel(key)
                emit("\(key).notice.one", ICloudSyncController.unconfirmedNotice(["standup"]))
                emit("\(key).notice.two", ICloudSyncController.unconfirmedNotice(["standup", "recap"]))
                if language == "en" { fields(item.name, config) }
            }
        }
    }

    static func fields(_ key: String, _ config: Config) {
        emit("\(key).examples", StartModel.examples.joined(separator: "\n"))
        for (index, example) in ([nil] + StartModel.examples).enumerated() {
            let field = StartModel.tryField(trigger: config.commandPrefix, example: example)
            emit("\(key).field.\(index)", field.preset + "|" + field.typed)
        }
    }
}

MainActor.assumeIsolated {
    SettingsModel.looksUpKeys = false
    Platform.current.secrets = .inMemory()
    NamedChild.run()
}

"""#
}

enum MagicKeyNamedStrokesHarness {
    static let swift = #"""

MainActor.assumeIsolated {
    func told(_ strokes: [StartModel.Stroke]) -> String {
        strokes.map { stroke in
            let held = stroke.held.union(stroke.shift ? .shift : [])
            return "\(stroke.keyCode),\(held.rawValue),\(Data(stroke.characters.utf8).base64EncodedString())"
        }.joined(separator: ";")
    }
    let combinations: [(String, KeyShortcut?)] = [
        ("commandSpace", KeyShortcut(keyCode: 0x31, modifiers: .command, name: "⌘Space")),
        ("optionSpace", KeyShortcut(keyCode: 0x31, modifiers: .option, name: "⌥Space")),
        ("controlF5", KeyShortcut(keyCode: 0x60, modifiers: .control, name: "⌃F5")),
        ("shiftF6", KeyShortcut(keyCode: 0x61, modifiers: .shift, name: "⇧F6")),
        ("controlShiftK", KeyShortcut(keyCode: 0x28, modifiers: [.control, .shift], name: "⌃⇧K")),
    ]
    for cancel in [false, true] {
        for (index, example) in ([nil] + StartModel.examples).enumerated() {
            for (name, chord) in combinations {
                let typed = StartModel.tryField(trigger: "", example: example).typed
                emit("strokes.\(name).\(cancel).\(index)", told(StartModel.strokes(for: typed, cancelFirst: cancel, chord: chord)))
            }
            let typed = StartModel.tryField(trigger: "@", example: example).typed
            emit("strokes.none.\(cancel).\(index)", told(StartModel.strokes(for: typed, cancelFirst: cancel, chord: nil)))
            emit("strokes.unsaid.\(cancel).\(index)", told(StartModel.strokes(for: typed, cancelFirst: cancel)))
        }
    }
}
fflush(stdout)
exit(0)
"""#
}

enum MagicKeyNamedInstallerHarness {
    static let swift = #"""

for item in namedCases {
    emit("\(item.name).\(language).details", Installer.installedDetails(trigger: item.stored, chord: item.chord))
}
for item in namedCases where item.chord == nil {
    emit("\(item.name).\(language).unsaid", Installer.installedDetails(trigger: item.stored))
}
fflush(stdout)
exit(0)
"""#
}
