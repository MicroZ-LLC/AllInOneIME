import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

// The magic key is the whole Mac number row (owner, 2026-12-01; #237): the Mac's half. The acceptance tests, written from
// the owner's words by an author other than the implementation's (whose changes don't edit them).
//
// The owner's spec, the points seen here:
//   1. Settings → Common's magic key card opens the whole Mac number row, left to right, 13 keys, each with both
//      legends as the keyboard prints them (the symbol typed with Shift on top, the key's own under it):
//      ~/` !/1 @/2 #/3 $/4 %/5 ^/6 &/7 */8 (/9 )/0 _/- +/=.
//   2. ( ) and _ are shown but disabled: they can't be chosen (`MagicKeyPicker.choose` is false and nothing changes),
//      and VoiceOver says they are "not available".
//   3. The keys that can be chosen are exactly ~ ! @ # $ % ^ & * +; @ is the default, and VoiceOver says so ("default",
//      "默认").
//   4. A config holding an older magic key, |, keeps it: it isn't on the row nor can be chosen, but is valid; the card
//      shows it (its legends | over \, its name "vertical bar", one more radio button after the row's, so that the
//      group's selection has a button); opening and closing the row, or a key that can't be chosen, leaves it as it is.
// Not seen here (no offline way to reach it): the arrow keys moving over ( ) and _ (a SwiftUI view's own state,
// `onKeyPress` on the row as drawn), the word "default" printed under the strip (in the view's body), and the window as
// drawn. The settings images and the self-test show those.
//
// As CommonOrderAcceptanceTests does it, the input method's sources (an executable target, which can't be imported)
// are compiled into a child process with main.swift's dispatch replaced; the row's view (MagicKeyRow.swift) goes in as a
// copy with an extension added at its end, so that the child reaches what VoiceOver is told of each key (the view's own
// `spoken`, `dimmed` and `choices`). The child prints the legends of each key and those names; its home is a folder of
// the test's: nothing reads the user's config.

@Suite(.serialized)
struct MagicKeyRowMacAcceptanceTests {
    /// The number row, left to right: the symbol on top, the key's own character under it.
    static let numberRow: [(top: String, bottom: String)] = [
        ("~", "`"), ("!", "1"), ("@", "2"), ("#", "3"), ("$", "4"), ("%", "5"), ("^", "6"), ("&", "7"), ("*", "8"),
        ("(", "9"), (")", "0"), ("_", "-"), ("+", "="),
    ]
    static let choosable = ["~", "!", "@", "#", "$", "%", "^", "&", "*", "+"]
    static let disabled = ["(", ")", "_"]

    // MARK: 1. The whole number row

    /// "13 keys, left to right": the row's symbols and the keys' own characters, in the keyboard's order.
    @Test func theRowIsTheWholeNumberRowLeftToRight() {
        let row = MagicKeyPicker.row
        #expect(row.count == 13, "the row has \(row.count) keys")
        #expect(row.map(\.symbol) == Self.numberRow.map(\.top), "top legends: \(row.map(\.symbol))")
        #expect(row.map(\.base) == Self.numberRow.map(\.bottom), "bottom legends: \(row.map(\.base))")
        for (key, expected) in zip(row, Self.numberRow) {
            #expect(key.symbol == expected.top && key.base == expected.bottom,
                    "\(key.symbol)/\(key.base) where the keyboard has \(expected.top)/\(expected.bottom)")
        }
    }

    /// "Dual legends": each key of the row as drawn, its symbol on top and its own character under it.
    @Test func eachKeyIsPrintedWithBothLegends() throws {
        let report = try MagicKeyRowChild.report.get()
        for expected in Self.numberRow {
            #expect(report["LEGEND_TOP\t\(expected.top)"] == expected.top,
                    "\(expected.top)'s top legend: \(report["LEGEND_TOP\t\(expected.top)"] ?? "none")")
            #expect(report["LEGEND_BOTTOM\t\(expected.top)"] == expected.bottom,
                    "\(expected.top)'s bottom legend: \(report["LEGEND_BOTTOM\t\(expected.top)"] ?? "none")")
        }
    }

    // MARK: 2. ( ) _ shown, disabled

    /// "( ) _ are shown but disabled: not choosable": on the row, `canChoose` false, and choosing one does nothing (the row
    /// stays open, nothing being chosen, nothing to save); a key that can be chosen still can afterwards.
    @Test func parenthesesAndUnderscoreAreShownButCannotBeChosen() {
        let symbols = MagicKeyPicker.row.map(\.symbol)
        for symbol in Self.disabled {
            #expect(symbols.contains(symbol), "\(symbol) isn't shown on the row")
            #expect(!MagicKeyPicker.canChoose(symbol), "\(symbol) can be chosen")
            var picker = MagicKeyPicker()
            picker.toggle()
            #expect(picker.isOpen)
            let taken = picker.choose(symbol)
            #expect(!taken, "choosing \(symbol) was taken")
            #expect(picker.isOpen && picker.choosing == nil, "choosing \(symbol) changed the row")
            let saved = picker.finish()
            #expect(saved == nil, "choosing \(symbol) gave \(saved ?? "") to save")
            #expect(picker.isOpen, "choosing \(symbol) closed the row")
            let other = picker.choose("#"), otherSaved = picker.finish()
            #expect(other && otherSaved == "#", "after \(symbol), # couldn't be chosen")
        }
    }

    /// "Accessibility says not available": VoiceOver's name of ( ) and _ says so, in English and in Chinese; no key that
    /// can be chosen says it.
    @Test func parenthesesAndUnderscoreAreNotAvailableToVoiceOver() throws {
        let report = try MagicKeyRowChild.report.get()
        for symbol in MagicKeyPicker.row.map(\.symbol) {
            let english = try #require(report["SPOKEN\ten\t\(symbol)"], "no English name for \(symbol)")
            let chinese = try #require(report["SPOKEN\tzh\t\(symbol)"], "no Chinese name for \(symbol)")
            let dimmed = Self.disabled.contains(symbol)
            #expect(english.contains("not available") == dimmed, "\(symbol): \"\(english)\"")
            #expect(chinese.contains("不可用") == dimmed, "\(symbol): \"\(chinese)\"")
            #expect(report["DIMMED\t\(symbol)"] == String(dimmed), "\(symbol) dimmed: \(report["DIMMED\t\(symbol)"] ?? "-")")
        }
    }

    // MARK: 3. The ten, and the default

    /// "The choosable magic keys are exactly ~ ! @ # $ % ^ & * +": the row's keys that can be chosen, the list the core
    /// checks; each chosen from the open row closes it and is the one to save.
    @Test func theTenCanBeChosenAndNothingElse() {
        let chosen = MagicKeyPicker.row.map(\.symbol).filter(MagicKeyPicker.canChoose)
        #expect(chosen == Self.choosable, "the row offers \(chosen)")
        #expect(Config.commandTriggers == Self.choosable, "the core offers \(Config.commandTriggers)")
        for symbol in Self.choosable {
            var picker = MagicKeyPicker()
            picker.toggle()
            let taken = picker.choose(symbol)
            #expect(taken, "\(symbol) can't be chosen")
            #expect(picker.choosing == symbol)
            let saved = picker.finish()
            #expect(saved == symbol, "\(symbol) isn't the one to save: \(saved ?? "nothing")")
            #expect(!picker.isOpen, "the row stays open after \(symbol)")
        }
    }

    /// "@ is the default and carries the default label": the default config's magic key, on the row, and VoiceOver's name
    /// for it says "default" ("默认" in Chinese), no other key's does.
    @Test func atSignIsTheDefaultAndSaysSo() throws {
        #expect(Config.default.commandTrigger == "@")
        #expect(MagicKeyPicker.row.contains { $0.symbol == "@" } && MagicKeyPicker.canChoose("@"))
        let report = try MagicKeyRowChild.report.get()
        for symbol in MagicKeyPicker.row.map(\.symbol) {
            let english = try #require(report["SPOKEN\ten\t\(symbol)"], "no English name for \(symbol)")
            let chinese = try #require(report["SPOKEN\tzh\t\(symbol)"], "no Chinese name for \(symbol)")
            #expect(english.contains("default") == (symbol == "@"), "\(symbol): \"\(english)\"")
            #expect(chinese.contains("默认") == (symbol == "@"), "\(symbol): \"\(chinese)\"")
        }
    }

    // MARK: 4. An older | kept

    /// "| is not in the row nor choosable but is valid"; the row opened and closed (the big key, Esc), or | chosen, gives
    /// nothing to save: the config's | stays.
    @Test func anOlderPipeIsValidButNotOnTheRowAndNeverChanged() throws {
        #expect(!MagicKeyPicker.row.contains { $0.symbol == "|" || $0.base == "|" }, "| is on the row")
        #expect(!MagicKeyPicker.canChoose("|"), "| can be chosen")
        #expect(Config.validCommandTrigger("|"), "| isn't valid")
        var config = try JSONDecoder().decode(Config.self, from: Data(#"{"commandTrigger": "|"}"#.utf8))
        #expect(config.commandTrigger == "|", "| is read as \(config.commandTrigger)")

        // What the card saves: a symbol `finish` gives back, nothing else.
        var saved: [String] = []
        var picker = MagicKeyPicker()
        picker.toggle()
        picker.toggle()
        saved += picker.finish().map { [$0] } ?? []
        #expect(!picker.isOpen, "the big key twice left the row open")
        picker.toggle()
        let escaped = picker.close()
        #expect(escaped && !picker.isOpen, "Esc didn't close the row")
        saved += picker.finish().map { [$0] } ?? []
        let escapedAgain = picker.close()
        #expect(!escapedAgain, "Esc on a closed row was taken")
        picker.toggle()
        let pipe = picker.choose("|")
        #expect(!pipe, "| was chosen")
        for symbol in Self.disabled {
            let taken = picker.choose(symbol)
            #expect(!taken, "\(symbol) was chosen")
        }
        #expect(picker.isOpen && picker.choosing == nil)
        saved += picker.finish().map { [$0] } ?? []
        #expect(saved.isEmpty, "the row gave \(saved) to save")
        for symbol in saved { config.commandTrigger = symbol }
        #expect(config.commandTrigger == "|", "the magic key is now \(config.commandTrigger)")
    }

    /// "The big key shows it": | is printed as on its key (| over \), VoiceOver names it ("vertical bar", "竖线") without
    /// "not available", and the row's radio group gets one more button for it, after the row's, so it is the one selected.
    @Test func anOlderPipeIsShownAsTheKeyInUse() throws {
        let report = try MagicKeyRowChild.report.get()
        #expect(report["LEGEND_TOP\t|"] == "|", "| on top: \(report["LEGEND_TOP\t|"] ?? "none")")
        #expect(report["LEGEND_BOTTOM\t|"] == "\\", "\\ under it: \(report["LEGEND_BOTTOM\t|"] ?? "none")")
        let english = try #require(report["SPOKEN\ten\t|"])
        let chinese = try #require(report["SPOKEN\tzh\t|"])
        #expect(english.contains("vertical bar") && !english.contains("not available"), "\"\(english)\"")
        #expect(chinese.contains("竖线") && !chinese.contains("不可用"), "\"\(chinese)\"")
        #expect(report["BIG_KEY\ten\t|"] == "vertical bar", "the big key: \(report["BIG_KEY\ten\t|"] ?? "none")")
        let row = MagicKeyPicker.row.map(\.symbol)
        #expect(report["CHOICES\t|"] == (row + ["|"]).joined(separator: " "), "with |: \(report["CHOICES\t|"] ?? "none")")
        #expect(report["CHOICES\t@"] == row.joined(separator: " "), "with @: \(report["CHOICES\t@"] ?? "none")")
    }
}

private enum MagicKeyRowChild {
    struct Failure: Error, CustomStringConvertible { let description: String }

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    /// The child's lines, compiled and run once for every test: a tag and its keys (tab-separated) to the value.
    static let report: Result<[String: String], Error> = Result { try run() }

    static func run() throws -> [String: String] {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("magic-key-row-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        // The child's home: never the user's config.
        let home = scratch.appendingPathComponent("home", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        let executable = try compile(into: scratch)
        let output = scratch.appendingPathComponent("output.log")
        fm.createFile(atPath: output.path, contents: nil)
        let handle = try FileHandle(forWritingTo: output)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(60)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            throw Failure(description: "the child timed out")
        }
        let lines = try String(contentsOf: output, encoding: .utf8)
        guard process.terminationStatus == 0 else { throw Failure(description: "the child failed:\n\(lines)") }
        var values: [String: String] = [:]
        for line in lines.split(separator: "\n") {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard fields.count >= 2, let tag = fields.first, tag == tag.uppercased(), tag != "FAIL" else { continue }
            values[fields.dropLast().joined(separator: "\t")] = fields.last
        }
        return values
    }

    /// main.swift as written up to its dispatch, then the harness; MagicKeyRow.swift with `probe` at its end; the rest of
    /// Sources/AllInOneIME as it is.
    static func compile(into scratch: URL) throws -> URL {
        let fm = FileManager.default
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no `let arguments = …`") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try (String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let rowName = "MagicKeyRow.swift"
        let row = try String(contentsOf: sources.appendingPathComponent(rowName), encoding: .utf8)
        let rowFile = scratch.appendingPathComponent(rowName)
        try (row + probe).write(to: rowFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && !["main.swift", rowName].contains($0.lastPathComponent) }
            .map(\.path).sorted()
        let executable = scratch.appendingPathComponent("magic-key-row")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path, rowFile.path] + others,
                                               executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = Set(swift.output.split(separator: "\n").filter { $0.contains("error:") }).sorted()
            throw Failure(description: "compiling Sources/AllInOneIME with the harness (MagicKeyNames.legends, "
                          + "MagicKeyRow's spoken, dimmed and choices):\n\(errors.joined(separator: "\n"))")
        }
        return executable
    }

    /// At the end of MagicKeyRow.swift's copy: what VoiceOver is told of each key, as the row's view says it.
    static let probe = #"""

// MARK: - MagicKeyRowMacAcceptanceTests' probe (in the child's copy only)

extension MagicKeyRow {
    static func acceptanceSpoken(_ symbol: String) -> String { spoken(symbol) }
    static func acceptanceDimmed(_ symbol: String) -> Bool { dimmed(symbol) }
    static func acceptanceChoices(selected: String) -> [String] { choices(selected: selected) }
}
"""#

    /// What follows main.swift's `let arguments = …` in the child: for each key of the row and |, LEGEND_TOP and
    /// LEGEND_BOTTOM (as its key is printed), DIMMED, and in each interface language SPOKEN (VoiceOver's name on the row)
    /// and BIG_KEY (the big key's value); CHOICES, the radio group's buttons with @, ~ or | in use.
    static let harness = #"""

// MARK: - MagicKeyRowMacAcceptanceTests' child (in place of main.swift's dispatch)

MainActor.assumeIsolated {
    // Never the user's config: the test's home.
    let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] ?? ""
    guard !home.isEmpty, Config.defaultURL.standardizedFileURL.path.hasPrefix(URL(fileURLWithPath: home).standardizedFileURL.path) else {
        print("FAIL the config file isn't in the test's home: \(Config.defaultURL.path)")
        exit(3)
    }
    let symbols = MagicKeyPicker.row.map(\.symbol) + ["|"]
    for symbol in symbols {
        let legends = MagicKeyNames.legends(symbol)
        print("LEGEND_TOP\t\(symbol)\t\(legends.top)")
        print("LEGEND_BOTTOM\t\(symbol)\t\(legends.bottom)")
        print("DIMMED\t\(symbol)\t\(MagicKeyRow.acceptanceDimmed(symbol))")
    }
    for language in ["en", "zh"] {
        UIText.choice = language
        for symbol in symbols {
            print("SPOKEN\t\(language)\t\(symbol)\t\(MagicKeyRow.acceptanceSpoken(symbol))")
            print("BIG_KEY\t\(language)\t\(symbol)\t\(MagicKeyNames.spoken(symbol))")
        }
    }
    for selected in ["@", "~", "|"] {
        print("CHOICES\t\(selected)\t\(MagicKeyRow.acceptanceChoices(selected: selected).joined(separator: " "))")
    }
    fflush(stdout)
}
exit(0)
"""#
}
