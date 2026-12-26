import AllInOneIMETestSupport
import Foundation

enum PackSwitchChild {
    struct Failure: Error, CustomStringConvertible { let description: String }

    struct Report: CustomStringConvertible {
        let values: [String: String]
        let killed: Bool
        let output: String

        subscript(key: String) -> String { values[key] ?? "not reported" }
        func seconds(_ key: String) -> Double { values[key].flatMap(Double.init) ?? -.infinity }
        var description: String { "the child said:\n\(output)" }
    }

    final class Home {
        let url = TestScratch.temporary("pack-switch-home-\(UUID().uuidString)", isDirectory: true)

        init() throws {
            try FileManager.default.createDirectory(at: url.appendingPathComponent("tmp"), withIntermediateDirectories: true)
        }

        deinit { try? FileManager.default.removeItem(at: url) }

        func run(_ scene: String, endsKilled: Bool = false) throws -> Report {
            let report = try PackSwitchChild.launch(scene, home: url)
            guard endsKilled ? report.killed : report["finished"] == "true" else {
                throw Failure(description: "\(scene) \(endsKilled ? "was not cut off" : "did not finish"): \(report)")
            }
            return report
        }
    }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ scene: String) throws -> Report { try Home().run(scene) }

    private static let scenes = [
        PackWaitsForQuietReproTests.scenes, PackQuietAcceptanceTests.scenes, PackTrialAcceptanceTests.scenes,
        PackSettlesAtStartAcceptanceTests.scenes, PackTurnsAcceptanceTests.scenes, PackAsksNobodyAcceptanceTests.scenes,
        PackNeighboursAcceptanceTests.scenes, PackRoomAcceptanceTests.scenes, PackSwitchClockTests.scenes,
        KoreanHindiPackUpdateAcceptanceTests.scenes, KoreanHindiPackUpdateTurnsAcceptanceTests.scenes,
        SentenceModelPackAcceptanceTests.scenes, ChineseCrashGuardAcceptanceTests.scenes,
    ]

    private static func compile() throws -> URL {
        let folder = TestScratch.temporary("pack-switch-child-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let list = "@MainActor let scenes: [String: Scene] = [\(scenes.map { "\($0.name).all" }.joined(separator: ", "))]"
            + ".reduce(into: [:]) { $0.merge($1) { first, _ in first } }\n"
        var own = ["StandIns": PackSwitchStandIns.swift, "Shelf": PackSwitchShelf.swift, "Stage": PackSwitchStage.swift, "Scenes": list]
        for scene in scenes { own[scene.name] = scene.swift }
        own["RemovalText"] = try removalText()
        var sources: [String] = []
        for (name, swift) in own.sorted(by: { $0.key < $1.key }) {
            let file = folder.appendingPathComponent("\(name).swift")
            try swift.write(to: file, atomically: true, encoding: .utf8)
            sources.append(file.path)
        }
        sources += ["LanguagePacks", "PackTrial", "RimeDirectories"]
            .map { repository.appendingPathComponent("Sources/AllInOneIME/\($0).swift").path }
            .filter { FileManager.default.fileExists(atPath: $0) }
        let executable = folder.appendingPathComponent("packswitch")
        let built = try SourceCompiler.compile(repository: repository, sources: sources, executable: executable,
                                               parseAsLibrary: true, timeout: 600)
        guard built.status == 0 else { throw Failure(description: "compiling the pack manager with its stand-ins:\n\(built.output)") }
        return executable
    }

    private static func removalText() throws -> String {
        let file = repository.appendingPathComponent("Sources/AllInOneIME/SentenceModelRow.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        guard let start = source.range(of: "\nextension LanguagePackManager {\n"),
              let end = source.range(of: "\n}\n", range: start.upperBound..<source.endIndex),
              source[start.upperBound..<end.lowerBound].contains("func addOnsRemoved(with") else {
            throw Failure(description: "no extension of LanguagePackManager with addOnsRemoved(with:) in \(file.path)")
        }
        return "import AllInOneIMECore\nimport Foundation\n" + source[start.lowerBound..<end.upperBound]
    }

    private static func launch(_ scene: String, home: URL) throws -> Report {
        let executable = try compiled.get()
        let log = home.appendingPathComponent("\(scene)-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [scene]
        process.environment = ProcessInfo.processInfo.environment
            .merging(["HOME": home.path, "CFFIXED_USER_HOME": home.path, "TMPDIR": home.path + "/tmp/",
                      "PACK_SWITCH_TABLES": CoreCheckout.url("LanguagePacks").path]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(180)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        let hangs = process.isRunning
        if hangs { kill(process.processIdentifier, SIGKILL) }
        process.waitUntilExit()
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        guard !hangs else { throw Failure(description: "\(scene) was still running after 180 s:\n\(output)") }
        let killed = process.terminationReason == .uncaughtSignal && process.terminationStatus == SIGKILL
        return Report(values: values(output), killed: killed, output: output + "it ended with \(process.terminationStatus)")
    }

    private static func values(_ output: String) -> [String: String] {
        var values: [String: String] = [:]
        for line in output.split(separator: "\n") where line.hasPrefix("REPORT ") {
            let pair = line.dropFirst("REPORT ".count)
            guard let equals = pair.firstIndex(of: "=") else { continue }
            values[String(pair[..<equals])] = String(pair[pair.index(after: equals)...])
        }
        return values
    }
}
