import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized)
struct Stable079LinkedSettingsTests {
    @Test(arguments: ["config", "jargon"]) func aWrittenTargetIsReadThroughItsLink(_ file: String) throws {
        let report = try Stable079LinkedSettingsChild.run("target-written", file)
        #expect(report["first"] == "one", "premise, the target read through the link: \(report)")
        #expect(report["linkDateKept"] == "true", "premise, the link's own date did not change: \(report)")
        #expect(report["second"] == "two", "the written target was not read again: \(report)")
    }

    @Test(arguments: ["config", "jargon"]) func aTargetReplacedByAnOlderFileIsReadAgain(_ file: String) throws {
        let report = try Stable079LinkedSettingsChild.run("target-older", file)
        #expect(report["first"] == "one", "premise, the target read through the link: \(report)")
        #expect(report["linkDateKept"] == "true", "premise, the link's own date did not change: \(report)")
        #expect(report["second"] == "older", "the older file in the target's place was not read: \(report)")
    }

    @Test func aLargeTargetIsReadOffTheKeyThroughItsLink() throws {
        let report = try Stable079LinkedSettingsChild.run("large-target", "config")
        #expect(report["first"] == "one" && report["large"] == "true", "premise, a large target read through the link: \(report)")
        #expect(report["onKey"] == "one" && report["settled"] == "false", "the large target was parsed on the key: \(report)")
        #expect(report["second"] == "two", "the written target was not read again: \(report)")
    }

    @Test func theLaunchReadsTheJargonWithTheDateItsFollowerCompares() throws {
        let warmUp = try AuditCSource.code("Sources/AllInOneIME/LaunchWarmUp.swift")
        let jargon = try AuditCSource.block(AuditCSource.code("Sources/AllInOneIME/LiveSettings.swift"), "enum LiveJargon")
        #expect(jargon.contains("date: { FileDate.followingLink($0.path) }"), "premise, the follower's date:\n\(jargon)")
        #expect(warmUp.contains("let date = FileDate.followingLink(url.path)"), "a linked jargon file is read twice at launch:\n\(warmUp)")
    }

    @Test(arguments: ["config", "jargon"]) func aLinkReplacedByOneToAnOlderTargetIsReadAgain(_ file: String) throws {
        let report = try Stable079LinkedSettingsChild.run("link-replaced", file)
        #expect(report["first"] == "one" && report["second"] == "older", "\(report)")
    }

    @Test(arguments: ["config", "jargon"]) func aDanglingLinkReadsAsAMissingFile(_ file: String) throws {
        let report = try Stable079LinkedSettingsChild.run("dangling", file)
        #expect(report["first"] == "none", "\(report)")
    }

    @Test(arguments: ["config", "jargon"]) func aPlainFileIsReadAgainOnlyWhenItsDateChanged(_ file: String) throws {
        let report = try Stable079LinkedSettingsChild.run("plain", file)
        #expect(report["first"] == "one", "\(report)")
        if file == "config" { #expect(report["sameDate"] == "one", "read again though its date did not change: \(report)") }
        #expect(report["second"] == "two", "the written file was not read again: \(report)")
    }
}

private enum Stable079LinkedSettingsChild {
    struct Failure: Error, CustomStringConvertible { var description: String }

    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(_ way: String, _ file: String) throws -> [String: String] {
        let executable = try compiled.get()
        let folder = TestScratch.temporary("stable079-linked-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let process = Process(), output = Pipe()
        process.executableURL = executable
        process.arguments = [way, file, folder.path]
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": folder.path, "HOME": folder.path]) { $1 }
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let told = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure(description: "the child (\(way) \(file)) failed (\(process.terminationStatus)):\n\(told)")
        }
        let pairs = told.split(separator: "\n").filter { $0.hasPrefix("REPORT ") }.map { line in
            line.dropFirst("REPORT ".count).split(separator: "=", maxSplits: 1).map(String.init)
        }
        return Dictionary(uniqueKeysWithValues: pairs.filter { $0.count == 2 }.map { ($0[0], $0[1]) })
    }

    static func compile() throws -> URL {
        let scratch = TestScratch.temporary("stable079-linked-child-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("LinkedSettings.swift")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let settings = repository.appendingPathComponent("Sources/AllInOneIME/LiveSettings.swift")
        let executable = scratch.appendingPathComponent("linked-settings")
        let swift = try SourceCompiler.compile(repository: repository, sources: [main.path, settings.path], executable: executable,
                                               parseAsLibrary: true, timeout: 300)
        guard swift.status == 0 else { throw Failure(description: "compiling LiveSettings.swift with the harness:\n\(swift.output)") }
        return executable
    }

    static let program = #"""
    import AllInOneIMECore
    import Foundation

    @main
    enum LinkedSettings {
        static let folder = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
        static let isConfig = CommandLine.arguments[2] == "config"
        static let read = folder.appendingPathComponent(isConfig ? "config.json" : "jargon.txt")
        static let config: Config = {
            var config = Config.default
            config.jargonFile = read.path
            return config
        }()

        static func main() throws {
            Config.selfTestURL = folder.appendingPathComponent("config.json")
            switch CommandLine.arguments[1] {
            case "target-written": try targetWritten()
            case "target-older": try targetOlder()
            case "large-target": try largeTarget()
            case "link-replaced": try linkReplaced()
            case "dangling": try dangling()
            case "plain": try plain()
            default: exit(2)
            }
        }

        static func targetWritten() throws {
            let target = folder.appendingPathComponent("target")
            try write("one", to: target, at: 100)
            try link(to: target, at: 200)
            say("first", value(expecting: "one"))
            let before = FileDate.own(read.path)
            try write("two", to: target, at: 300)
            say("linkDateKept", FileDate.own(read.path) == before)
            say("second", value(expecting: "two"))
        }

        static func targetOlder() throws {
            let target = folder.appendingPathComponent("target")
            try write("one", to: target, at: 100)
            try link(to: target, at: 200)
            say("first", value(expecting: "one"))
            let before = FileDate.own(read.path)
            try write("older", to: target, at: 50)
            say("linkDateKept", FileDate.own(read.path) == before)
            say("second", value(expecting: "older"))
        }

        static func largeTarget() throws {
            let target = folder.appendingPathComponent("target")
            try write("one", to: target, at: 100, padding: Int(LiveConfig.parsedOnKeyBytes))
            try link(to: target, at: 200)
            say("large", (try Data(contentsOf: read)).count > Int(LiveConfig.parsedOnKeyBytes))
            say("first", value(expecting: "one"))
            try write("two", to: target, at: 300, padding: Int(LiveConfig.parsedOnKeyBytes))
            let onKey = LiveConfig.latest
            say("onKey", onKey.config?.yourName ?? "none")
            say("settled", onKey.settled)
            let deadline = Date().addingTimeInterval(10)
            while value(expecting: "two") != "two", Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            say("second", value(expecting: "two"))
        }

        static func linkReplaced() throws {
            let (target, older) = (folder.appendingPathComponent("target"), folder.appendingPathComponent("older"))
            try write("one", to: target, at: 200)
            try write("older", to: older, at: 50)
            try link(to: target, at: 100)
            say("first", value(expecting: "one"))
            try FileManager.default.removeItem(at: read)
            try link(to: older, at: 300)
            say("second", value(expecting: "older"))
        }

        static func dangling() throws {
            try link(to: folder.appendingPathComponent("gone"), at: 100)
            say("first", value(expecting: "none"))
        }

        static func plain() throws {
            try write("one", to: read, at: 100)
            say("first", value(expecting: "one"))
            try write("two", to: read, at: 100)
            if isConfig { say("sameDate", value(expecting: "one")) }
            try write("two", to: read, at: 200)
            say("second", value(expecting: "two"))
        }

        static func value(expecting expected: String) -> String {
            guard !isConfig else { return LiveConfig.currentIfValid.map { $0.yourName.isEmpty ? "none" : $0.yourName } ?? "invalid" }
            if !LiveJargon.entries(for: config).isEmpty { LiveJargon.take(url: read, date: .distantPast, entries: []) }
            let deadline = Date().addingTimeInterval(10)
            while jargon != expected, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            return jargon
        }

        static var jargon: String { LiveJargon.entries(for: config).first?.term ?? "none" }

        static func write(_ value: String, to url: URL, at seconds: Int, padding: Int = 0) throws {
            if isConfig {
                var config = Config.default
                config.yourName = value
                try (JSONEncoder().encode(config) + Data(repeating: 0x20, count: padding)).write(to: url)
            } else {
                try Data(value.utf8).write(to: url)
            }
            try date(url, seconds)
        }

        static func link(to target: URL, at seconds: Int) throws {
            try FileManager.default.createSymbolicLink(at: read, withDestinationURL: target)
            try date(read, seconds)
        }

        static func date(_ url: URL, _ seconds: Int) throws {
            let time = timespec(tv_sec: 1_700_000_000 + seconds, tv_nsec: 0)
            guard utimensat(AT_FDCWD, url.path, [time, time], AT_SYMLINK_NOFOLLOW) == 0 else {
                throw CocoaError(.fileWriteUnknown)
            }
        }

        static func say(_ key: String, _ value: Any) { print("REPORT \(key)=\(value)") }
    }
    """#
}
