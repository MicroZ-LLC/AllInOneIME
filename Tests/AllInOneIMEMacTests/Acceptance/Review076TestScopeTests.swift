import Foundation
import Testing

// The 0.7.6 review's item 35: Scripts/test-scope.sh, which tells a pull request's test jobs from the paths it changed,
// leaves the updater's end-to-end test (`make update-test`: `make app settings-app`, then Scripts/test-update.sh) out
// for changes that test runs on. A pull request that only changes one of these merges without it; the next push to a
// release branch is the first to run it.
//
// Rewritten for the core split (0.7.9, SPEC "Core in one place", 1a and 2c): the core is no folder of this repository
// any more but a package pinned in Package.swift and Package.resolved. So test-scope.sh prints no `core` line (the
// core's tests run in the Core repository's own gate) and has no rule for a path in the old Core folder; a change of
// the pin (either Package file) asks for mac-test and the updater's test (mac-test runs the pinned core's with-app and
// hosted-skip tests); docs-only changes still run no tests. It reads the hosted-skips list from the core's checkout
// (`make test-mac` exports ALLINONEIME_CORE_DIR, which the runner here passes on). Scripts/test-scope-test.sh (part of
// `make lint`) holds the table of its answers and changes with it.

struct Review076TestScopeTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    struct Failure: Error, CustomStringConvertible { var description: String }

    /// Scripts/test-scope.sh's answer for a change of `paths`: each `name=value` line it printed.
    static func scope(_ paths: [String]) throws -> [String: String] {
        let core = try CoreCheckout.require()
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [repository.appendingPathComponent("Scripts/test-scope.sh").path]
        process.currentDirectoryURL = repository
        // As `make test-mac` runs it: the core's checkout named.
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

    /// The workflow that runs the updater's test and decides when (its `update` step and the release-branch rule), and
    /// what makes the apps it updates (the Makefile).
    @Test(arguments: [".github/workflows/quality.yml", "Makefile"])
    func aChangeTheUpdatersTestRunsOnAsksForIt(_ path: String) throws {
        let answer = try Self.scope([path])
        #expect(answer["update"] == "true", "a pull request that changes only \(path) skips `make update-test`: \(answer)")
        #expect(answer["mac"] == "true", "the updater's test runs in mac-test: \(answer)")
    }

    /// The core's pin: Package.swift names the core's revision (or, at release, its version) and Package.resolved holds
    /// the commit. A new pin is new core code in every app the updater's test builds, and mac-test is where the pinned
    /// core's with-app and hosted-skip tests run: a pin change asks for both (SPEC 1a, test-scope.sh; 2c).
    @Test(arguments: [["Package.swift"], ["Package.resolved"], ["Package.swift", "Package.resolved"]])
    func aChangeOfTheCoresPinAsksForMacTestAndTheUpdatersTest(_ paths: [String]) throws {
        let answer = try Self.scope(paths)
        #expect(answer["mac"] == "true", "a pull request that changes only \(paths) (the core's pin) skips mac-test: \(answer)")
        #expect(answer["update"] == "true",
                "a pull request that changes only \(paths) (the core's pin) skips `make update-test`: \(answer)")
    }

    /// The resources `make app` and `make settings-app` put in the apps the updater's test installs, updates and
    /// checks, besides the Info.plist files, entitlements and profile the script already knows: the interface text's
    /// catalog (compiled into every app; a catalog that doesn't compile fails `make app`), the user guide, the AI
    /// logos, the Info.plist's own strings and the Lua filter copied beside rime's. A change that breaks one of them
    /// breaks the build the updater's test starts with. (The core's catalog and resources come with the pin.)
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

    /// What needs no updater's test still doesn't ask for it (a guard for the fix: not "always").
    @Test(arguments: ["docs/user-guide.md", "Sources/AllInOneIME/CandidatePanel.swift"])
    func aChangeTheUpdatersTestDoesntRunOnStillSkipsIt(_ path: String) throws {
        #expect(try Self.scope([path])["update"] == "false")
    }

    /// The Mac's own code still asks for mac-test.
    @Test(arguments: ["Sources/AllInOneIME/CandidatePanel.swift", "Tests/AllInOneIMEMacTests/SourceCompiler.swift"])
    func aChangeOfTheMacsCodeAsksForMacTest(_ path: String) throws {
        let answer = try Self.scope([path])
        #expect(answer["mac"] == "true", "a pull request that changes only \(path) skips mac-test: \(answer)")
    }

    /// Docs only: no test job at all.
    @Test(arguments: [["docs/user-guide.md"], ["AGENTS.md"], ["CLAUDE.md"], ["docs/user-guide.md", "AGENTS.md", "CLAUDE.md"]])
    func aDocsOnlyChangeRunsNoTests(_ paths: [String]) throws {
        let answer = try Self.scope(paths)
        #expect(answer["mac"] == "false" && answer["update"] == "false",
                "a pull request that changes only \(paths) (docs) runs tests: \(answer)")
    }

    /// The core's tests run in the Core repository's gate, not here: the script prints `mac` and `update` only, never
    /// `core` (quality.yml has no core-test job to give it to).
    @Test(arguments: [["Sources/AllInOneIME/CandidatePanel.swift"], ["Package.resolved"], ["docs/user-guide.md"],
                      [".github/workflows/quality.yml", "Scripts/test-scope.sh"]])
    func theScriptPrintsNoCoreLine(_ paths: [String]) throws {
        let answer = try Self.scope(paths)
        #expect(answer["core"] == nil, "test-scope.sh still prints a `core` line for \(paths): \(answer)")
        #expect(Set(answer.keys) == ["mac", "update"], "test-scope.sh should print exactly `mac=` and `update=`: \(answer)")
    }

    /// No rule for a path in the old Core folder is left in the script (there is no Core folder), and it doesn't read
    /// the hosted-skips list from `../Core`: it reads it from the core's checkout. Comment lines aside.
    @Test func theScriptHasNoCoreFolderRules() throws {
        let script = try String(contentsOf: Self.repository.appendingPathComponent("Scripts/test-scope.sh"), encoding: .utf8)
        let code = script.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        let corePath = try Regex(#"(^|[\s|('"/])Core\/"#)
        let named = code.filter { $0.contains(corePath) }
        #expect(named.isEmpty, Comment(rawValue: "Scripts/test-scope.sh still names the Core folder (read the core from its checkout, "
                + "rule nothing on paths in the old Core folder): \(named.joined(separator: "\n"))"))
    }
}
