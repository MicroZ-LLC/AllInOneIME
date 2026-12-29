import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct AfterAnUpdateTests {
    typealias Named = MagicKeyNamed

    static let installer: Result<[String: String], Error> = Result {
        let executable = try Named.compile("AllInOneIMEInstaller", harness: MagicKeyNamedHarness.shared + installerHarness,
                                           until: "\n// MARK: Start\n", or: "\nswitch CommandLine.arguments")
        return try ["en", "zh-Hans"].reduce(into: [:]) { told, language in
            told.merge(try Named.run(executable, language: language)) { $1 }
        }
    }

    static let installerHarness = #"""

for item in namedCases {
    emit("\(item.name).\(language).new", Installer.installedDetails(trigger: item.stored, chord: item.chord))
    emit("\(item.name).\(language).updated", Installer.updatedDetails(trigger: item.stored, chord: item.chord))
}
fflush(stdout)
exit(0)
"""#

    @Test(arguments: Named.chords + Named.symbols)
    func onlyANewInstallAsksToSignIn(item: Named.Case) throws {
        let told = try Self.installer.get()
        for language in ["en", "zh-Hans"] {
            let new = try #require(told["\(item.name).\(language).new"])
            let updated = try #require(told["\(item.name).\(language).updated"])
            #expect(!updated.isEmpty && new.hasPrefix(updated) && new != updated, "\(item), \(language): \(updated)")
            #expect(updated.contains(item.key(language)) && !updated.contains("200"), "\(item), \(language): \(updated)")
        }
    }

    @Test func theInstallersWindowTellsAnUpdateFromANewInstall() throws {
        let code = try AuditCSource.code("Sources/AllInOneIMEInstaller/main.swift")
        #expect(code.range(of: #"fresh \? Installer\.installedDetails\([^\n]*\n\s*: Installer\.updatedDetails\("#, options: .regularExpression) != nil)
    }

    @Test func whatAnUpdateLeftJustNowIsDeletedLaterWithoutARestart() throws {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("update-leftovers-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("main.swift")
        try Self.leftoversHarness.write(to: main, atomically: true, encoding: .utf8)
        let executable = scratch.appendingPathComponent("leftovers")
        let source = Named.repository.appendingPathComponent("Sources/AllInOneIME/Updates+Leftovers.swift")
        let swift = try SourceCompiler.compile(repository: Named.repository, sources: [main.path, source.path], executable: executable, timeout: 900)
        try #require(swift.status == 0, "\(swift.output)")
        let work = scratch.appendingPathComponent("Updates.noindex", isDirectory: true)
        let result = try ProcessOutput.run(executable, [work.path], timeout: 120)
        #expect(result.status == 0 && String(decoding: result.output, as: UTF8.self) == """
            at first: result.json update-kept update-new update-own
            later: result.json update-kept update-own

            """, "\(String(decoding: result.output + result.errors, as: UTF8.self))")
    }

    static let leftoversHarness = #"""
import Foundation

let work = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
func make(_ name: String) throws {
    try FileManager.default.createDirectory(at: work.appendingPathComponent(name), withIntermediateDirectories: true)
}
func left() throws -> String { try FileManager.default.contentsOfDirectory(atPath: work.path).sorted().joined(separator: " ") }

let recent: TimeInterval = 10
try make("update-old/new")
try make("update-kept/previous")
try Data("{}".utf8).write(to: work.appendingPathComponent("result.json"))
for name in ["update-old", "update-kept"] {
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -100)], ofItemAtPath: work.appendingPathComponent(name).path)
}
try make("update-new/new")
Thread.sleep(forTimeInterval: 0.1)
UpdateLeftovers.clearLeftovers(in: work, started: Date(), inUseFor: recent)
Thread.sleep(forTimeInterval: 0.1)
try make("update-own/new")
Thread.sleep(forTimeInterval: 3)
print("at first: \(try left())")
Thread.sleep(forTimeInterval: recent + 3)
print("later: \(try left())")
"""#

    @Test func aPackThatCouldNotBeRemovedKeepsWhatWasAddedToIt() throws {
        let remove = try AuditCSource.block(AuditCSource.code("Sources/AllInOneIME/LanguagePacks.swift"), "func removeNow(")
        let removed = try #require(remove.range(of: "try store.remove(pack)"))
        let addOns = try #require(remove.range(of: "removeAddOns(of: pack)"))
        let failed = try #require(remove.range(of: "} catch {"))
        #expect(removed.upperBound < addOns.lowerBound && addOns.upperBound < failed.lowerBound, "\(remove)")
    }
}
