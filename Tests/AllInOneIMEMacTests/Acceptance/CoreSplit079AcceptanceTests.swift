import Foundation
import Testing

// Acceptance (0.7.9, "Core in one place", written from its spec by the test agent, not the implementer): the cut
// itself. MicroZ-LLC/AllInOneIME-Core is the only source of the core: this repository has no Core folder, no mirror
// script and no split-paths check; Package.swift depends on the Core repository by URL, pinned to a revision during a
// cycle and to an exact version at release (SPEC 2a), and Package.resolved holds that pin; the core's own gate (its
// tests, the iOS build, the portability lint) runs in the Core repository, so the Makefile has no test-core, check-ios
// or portable target and quality.yml no core-test job; `make lint` checks the pin (core-pin). The tests read the core's
// files from its checkout (CoreCheckout), which `make test-mac` names in ALLINONEIME_CORE_DIR.

struct CoreSplit079AcceptanceTests {
    static let repository = CoreCheckout.repository
    static let coreURL = "https://github.com/MicroZ-LLC/AllInOneIME-Core.git"

    static func read(_ path: String) throws -> String {
        try String(contentsOf: repository.appendingPathComponent(path), encoding: .utf8)
    }

    /// The files git tracks below `path` (and those it would: new, not ignored).
    static func tracked(_ path: String) throws -> [String] {
        let git = Process(), output = Pipe()
        git.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        git.arguments = ["-C", repository.path, "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", path]
        git.standardOutput = output
        git.standardError = FileHandle.nullDevice
        try git.run()
        let listed = output.fileHandleForReading.readDataToEndOfFile()
        git.waitUntilExit()
        try #require(git.terminationStatus == 0, "git ls-files failed in \(repository.path)")
        return listed.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
    }

    /// The rule for `target` in the Makefile: its line (`target: prerequisites`, with its continuation lines) and its
    /// recipe (the tab-indented lines after it), or nil when there is no such rule.
    static func makeRule(_ target: String, in makefile: String) -> String? {
        let lines = makefile.components(separatedBy: "\n")
        let head = try? Regex("^" + NSRegularExpression.escapedPattern(for: target) + #"\s*:(?!=)"#)
        guard let head, let start = lines.firstIndex(where: { $0.firstMatch(of: head) != nil }) else { return nil }
        var rule = [lines[start]], i = start
        while lines[i].hasSuffix("\\"), i + 1 < lines.count { i += 1; rule.append(lines[i]) }
        i += 1
        while i < lines.count, lines[i].hasPrefix("\t") { rule.append(lines[i]); i += 1 }
        return rule.joined(separator: "\n")
    }

    // MARK: - The repository

    @Test func theRepositoryHasNoCoreFolder() throws {
        let left = try Self.tracked("Core")
        #expect(left.isEmpty, Comment(rawValue: "the Core folder is still in the repository (\(left.count) files, e.g. \(left.prefix(3))): the core "
                + "lives in \(Self.coreURL) only. `git rm -r Core` and read its files from the checkout (CoreCheckout)."))
    }

    @Test(arguments: ["Scripts/mirror-core.sh", "Scripts/check-split-paths.sh"])
    func theMirrorScriptsAreGone(_ path: String) {
        #expect(!FileManager.default.fileExists(atPath: Self.repository.appendingPathComponent(path).path),
                Comment(rawValue: "\(path) is still there: with no Core folder there is nothing to mirror or keep splittable. Delete it "
                + "(the release's tag step on the Core repository replaces the mirror)."))
    }

    /// The core's checkout is where the tests read it from (ALLINONEIME_CORE_DIR, else .build/checkouts).
    @Test func theCoresCheckoutIsThere() throws {
        let root = try CoreCheckout.require()
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("Sources/AllInOneIMECore").path),
                "\(root.path) has no Sources/AllInOneIMECore: \(CoreCheckout.variable) doesn't name the core's package")
    }

    // MARK: - The pin

    @Test func thePackageDependsOnTheCoreRepositoryByURLAndAFixedRequirement() throws {
        let code = Manifest.code(try Self.read("Package.swift"))
        let byURL = try Regex(#"\.package\(\s*url:\s*""# + NSRegularExpression.escapedPattern(for: Self.coreURL)
                              + #""\s*,\s*(revision|exact):"#)
        #expect(code.contains(byURL), Comment(rawValue: "Package.swift should name the core as `.package(url: \"\(Self.coreURL)\", "
                + "revision: <a commit on Core's release-X.Y.Z>)` (or `exact: \"X.Y.Z\"` at release): no branch, no range"))
        #expect(!code.contains(".package(path:"),
                "Package.swift still depends on a local folder (`.package(path:`): the core comes from its repository by URL")
        let identity = try Regex(#"let\s+corePackage\s*=\s*"allinoneime-core""#)
        #expect(code.contains(identity), "Package.swift's `corePackage` should be \"allinoneime-core\" (the URL's identity)")
    }

    @Test func packageResolvedHoldsTheCoresPin() throws {
        let data = try Data(contentsOf: Self.repository.appendingPathComponent("Package.resolved"))
        let resolved = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any], "Package.resolved isn't JSON")
        let pins = try #require(resolved["pins"] as? [[String: Any]], "Package.resolved has no pins")
        let pin = try #require(pins.first { $0["identity"] as? String == "allinoneime-core" },
                               "Package.resolved has no pin for allinoneime-core: run `swift package resolve` and commit it")
        #expect((pin["location"] as? String)?.lowercased() == Self.coreURL.lowercased(),
                "the allinoneime-core pin's location is \(pin["location"] ?? "none"), not \(Self.coreURL)")
        let state = try #require(pin["state"] as? [String: Any], "the allinoneime-core pin has no state")
        let revision = try #require(state["revision"] as? String, "the allinoneime-core pin has no revision")
        #expect(revision.count == 40 && revision.allSatisfy(\.isHexDigit), "the pin's revision isn't a commit: \(revision)")
        #expect(state["branch"] == nil, "the core is pinned to a branch (\(state["branch"] ?? "")): pin a revision or a version")
        // The commit Package.swift names, when it names one, is the one resolved.
        let manifest = Manifest.code(try Self.read("Package.swift"))
        let commit = try Regex(#""([0-9a-f]{40})""#)
        let commits = Set(manifest.matches(of: commit).compactMap { $0.output[1].substring.map(String.init) })
        if commits.count == 1, let named = commits.first {
            #expect(named == revision, "Package.swift pins \(named) but Package.resolved has \(revision): run `swift package resolve`")
        }
    }

    // MARK: - The Makefile and CI

    @Test(arguments: ["test-core", "check-ios", "portable"])
    func theMakefileHasNoCoreOnlyTarget(_ target: String) throws {
        let makefile = try Self.read("Makefile")
        #expect(Self.makeRule(target, in: makefile) == nil,
                "the Makefile still has `\(target):`: it is the Core repository's now (its Makefile or CI). Delete it here")
    }

    @Test func lintChecksTheCoresPin() throws {
        let makefile = try Self.read("Makefile")
        let lint = try #require(Self.makeRule("lint", in: makefile), "the Makefile has no `lint:` rule")
        let corePin = try Regex(#"(^|\s)core-pin(\s|$)"#)
        #expect(lint.contains(corePin),
                Comment(rawValue: "`make lint` should run `core-pin` (Scripts/check-core-pin.sh: the pinned commit is on Core's "
                + "release-<VERSION> and never moves back): \(lint)"))
        #expect(Self.makeRule("core-pin", in: makefile) != nil, "the Makefile has no `core-pin:` rule")
        #expect(FileManager.default.fileExists(atPath: Self.repository.appendingPathComponent("Scripts/check-core-pin.sh").path),
                "Scripts/check-core-pin.sh (make lint's core-pin) is missing")
    }

    /// `make test-mac` names the core's checkout to the tests (CoreCheckout reads it).
    @Test func testMacNamesTheCoresCheckout() throws {
        let makefile = try Self.read("Makefile")
        let testMac = try #require(Self.makeRule("test-mac", in: makefile), "the Makefile has no `test-mac:` rule")
        #expect(testMac.contains(CoreCheckout.variable) || makefile.contains("export \(CoreCheckout.variable)"),
                Comment(rawValue: "`make test-mac` should export \(CoreCheckout.variable) (the core's folder, Scripts/core-dir.sh) to the "
                + "tests: \(testMac)"))
    }

    @Test(arguments: ["core-test-linux", "core-test-macos"])
    func qualityHasNoCoreTestJob(_ job: String) throws {
        let workflow = try Self.read(".github/workflows/quality.yml")
        #expect(!workflow.contains(job), Comment(rawValue: ".github/workflows/quality.yml still has `\(job)` (a job, or the gate's needs): "
                + "the core's tests run in the Core repository's own Quality gate. Delete it here"))
    }
}
