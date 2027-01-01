import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct FirstInstallPartsTests {
    @Test func whatCameOfTheReminderIsSaidOnceTheStartStaysInFront() throws {
        let said = try Self.run(["Steady.swift"], """
        @MainActor func looks(_ seen: [Bool]) async -> Int {
            var asked = 0
            await Steady.wait(every: .zero) {
                asked += 1
                return seen[min(asked, seen.count) - 1]
            }
            return asked
        }
        print(await looks([true]), await looks([true, true, false, true]), await looks([false]))
        """)
        #expect(said == "4 7 10", "System Settings comes up after the answer and takes the message with it")
    }

    @Test func anInputSourceAddedInSystemSettingsIsListedAndNotWrittenAgain() throws {
        let said = try Self.run(["InputSourceList.swift"], """
        let ours = "com.allinoneime.inputmethod.AllInOneIME"
        let system: [[String: Any]] = [["Bundle ID": "com.apple.PressAndHold", "InputSourceKind": "Non Keyboard Input Method"]]
        let added = [InputSourceList.entry(bundleID: ours)]
        let beta = [InputSourceList.entry(bundleID: ours + "Beta")]
        print(InputSourceList.isListed(ours, in: system, or: added), InputSourceList.isListed(ours, in: nil, or: added),
              InputSourceList.isListed(ours, in: system + added, or: nil), InputSourceList.isListed(ours, in: system, or: beta),
              InputSourceList.isListed(ours, in: nil, or: nil), InputSourceList.adding(ours, to: system, unlessIn: added) == nil,
              InputSourceList.adding(ours, to: system, unlessIn: beta)?.count ?? 0)
        """)
        #expect(said == "true true true false false true 2")
    }

    private static func run(_ files: [String], _ program: String) throws -> String {
        let repository = ControllerOffMainChild.repository
        let scratch = TestScratch.temporary("first-install-parts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let (main, executable) = (scratch.appendingPathComponent("main.swift"), scratch.appendingPathComponent("parts"))
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = files.map { repository.appendingPathComponent("Sources/AllInOneIMEMac/" + $0).path }
        let built = try SourceCompiler.compile(repository: repository, sources: sources + [main.path], executable: executable,
                                               parseAsLibrary: false, timeout: 300)
        try #require(built.status == 0, "\(built.output)")
        let (process, output) = (Process(), Pipe())
        process.executableURL = executable
        process.standardOutput = output
        try process.run()
        let said = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: said, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
