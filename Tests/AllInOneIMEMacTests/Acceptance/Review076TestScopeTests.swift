import Foundation
import Testing

struct Review076TestScopeTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    struct Failure: Error, CustomStringConvertible { var description: String }

    static func scope(_ paths: [String]) throws -> [String: String] {
        let core = try CoreCheckout.require()
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [repository.appendingPathComponent("Scripts/test-scope.sh").path]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging([CoreCheckout.variable: core.path]) { $1 }
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        try input.fileHandleForWriting.write(contentsOf: Data((paths.joined(separator: "\n") + "\n").utf8))
        try input.fileHandleForWriting.close()
        let printed = String(decoding: try output.fileHandleForReading.readToEnd() ?? Data(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(description: "test-scope.sh failed (\(process.terminationStatus)): \(printed)") }
        var answer: [String: String] = [:]
        for line in printed.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { answer[String(parts[0])] = String(parts[1]) }
        }
        return answer
    }

    @Test(arguments: [".github/workflows/quality.yml", "Makefile"])
    func aChangeTheUpdatersTestRunsOnAsksForIt(_ path: String) throws {
        let answer = try Self.scope([path])
        #expect(answer["update"] == "true", "a pull request that changes only \(path) skips `make update-test`: \(answer)")
        #expect(answer["mac"] == "true", "the updater's test runs in mac-test: \(answer)")
    }

    @Test(arguments: [["Package.swift"], ["Package.resolved"], ["Package.swift", "Package.resolved"]])
    func aChangeOfTheCoresPinAsksForMacTestAndTheUpdatersTest(_ paths: [String]) throws {
        let answer = try Self.scope(paths)
        #expect(answer["mac"] == "true", "a pull request that changes only \(paths) (the core's pin) skips mac-test: \(answer)")
        #expect(answer["update"] == "true",
                "a pull request that changes only \(paths) (the core's pin) skips `make update-test`: \(answer)")
    }

    @Test(arguments: [
        "Resources/Localizable.xcstrings",
        "Resources/user-guide.md",
        "Resources/AILogos/anthropic.pdf",
        "Resources/en.lproj/InfoPlist.strings",
        "Resources/rime/lua/allinoneime_removed.lua",
    ])
    func aChangeToWhatGoesIntoTheAppsAsksForTheUpdatersTest(_ path: String) throws {
        let answer = try Self.scope([path])
        #expect(answer["update"] == "true", "a pull request that changes only \(path) skips `make update-test`: \(answer)")
        #expect(answer["mac"] == "true", "the updater's test runs in mac-test: \(answer)")
    }

    @Test(arguments: ["docs/user-guide.md", "Sources/AllInOneIME/CandidatePanel.swift"])
    func aChangeTheUpdatersTestDoesntRunOnStillSkipsIt(_ path: String) throws {
        #expect(try Self.scope([path])["update"] == "false")
    }

    @Test(arguments: ["Sources/AllInOneIME/CandidatePanel.swift", "Tests/AllInOneIMEMacTests/SourceCompiler.swift"])
    func aChangeOfTheMacsCodeAsksForMacTest(_ path: String) throws {
        let answer = try Self.scope([path])
        #expect(answer["mac"] == "true", "a pull request that changes only \(path) skips mac-test: \(answer)")
    }

    @Test(arguments: [["docs/user-guide.md"], ["AGENTS.md"], ["CLAUDE.md"], ["docs/user-guide.md", "AGENTS.md", "CLAUDE.md"]])
    func aDocsOnlyChangeRunsNoTests(_ paths: [String]) throws {
        let answer = try Self.scope(paths)
        #expect(answer["mac"] == "false" && answer["update"] == "false",
                "a pull request that changes only \(paths) (docs) runs tests: \(answer)")
    }

    @Test(arguments: [["Sources/AllInOneIME/CandidatePanel.swift"], ["Package.resolved"], ["docs/user-guide.md"],
                      [".github/workflows/quality.yml", "Scripts/test-scope.sh"]])
    func theScriptPrintsNoCoreLine(_ paths: [String]) throws {
        let answer = try Self.scope(paths)
        #expect(answer["core"] == nil, "test-scope.sh still prints a `core` line for \(paths): \(answer)")
        #expect(Set(answer.keys) == ["mac", "update"], "test-scope.sh should print exactly `mac=` and `update=`: \(answer)")
    }

    @Test func theScriptHasNoCoreFolderRules() throws {
        let script = try String(contentsOf: Self.repository.appendingPathComponent("Scripts/test-scope.sh"), encoding: .utf8)
        let code = script.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        let corePath = try Regex(#"(^|[\s|('"/])Core\/"#)
        let named = code.filter { $0.contains(corePath) }
        #expect(named.isEmpty, Comment(rawValue: "Scripts/test-scope.sh still names the Core folder (read the core from its checkout, "
                + "rule nothing on paths in the old Core folder): \(named.joined(separator: "\n"))"))
    }
}
