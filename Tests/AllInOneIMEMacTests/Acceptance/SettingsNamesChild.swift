import AllInOneIMECore
import Foundation
import os

enum SettingsNames {
    typealias Case = MagicKeyNamed.Case

    struct Output: Sendable {
        var values: [String: String]
        var lines: [String]

        func texts(_ item: Case, _ language: String, _ place: String) -> [String] {
            let shown = values["\(item.name).\(language).\(place)"] ?? ""
            let written = item.chord.map {
                shown.replacingOccurrences(of: MagicChord.spokenName($0, language: language), with: MagicChord.name($0, language: language))
            }
            return (written ?? shown).split { $0 == "\u{1E}" || $0 == "\u{FFFC}" }.map(String.init)
        }

        func places(_ item: Case, _ language: String) -> Set<String> {
            let start = "\(item.name).\(language)."
            return Set(values.keys.filter { $0.hasPrefix(start) }.map { String($0.dropFirst(start.count)) })
        }

        func list(_ item: Case) -> [String] {
            guard let begin = lines.firstIndex(of: "LIST\t\(item.name)\tbegin"),
                  let end = lines[begin...].firstIndex(where: { $0.hasPrefix("LIST\t\(item.name)\tend") }) else { return [] }
            return Array(lines[(begin + 1)..<end])
        }

        func joined(_ other: Output) -> Output { Output(values: values.merging(other.values) { $1 }, lines: lines + other.lines) }
    }

    static let optionSpace = KeyShortcut(keyCode: 0x31, modifiers: .option, name: "⌥Space")
    static let chord = Case(name: "tildeChord", stored: "~", chord: optionSpace)
    static let tilde = Case(name: "tilde", stored: "~")
    static let at = Case(name: "at", stored: "@")
    static let languages = ["en", "zh-Hans"]

    static let runs: (pages: Result<Output, Error>, shift: Result<Output, Error>, redesign: Result<Output, Error>) = {
        let child = Result { try compile() }, ways = languages + ["shift"] + languages.map { "redesign-" + $0 }
        let told = OSAllocatedUnfairLock(initialState: [String: Result<Output, Error>]())
        DispatchQueue.concurrentPerform(iterations: ways.count) { index in
            let result = child.flatMap { executable in Result { try run(executable, ways[index]) } }
            told.withLock { $0[ways[index]] = result }
        }
        func result(_ way: String) -> Result<Output, Error> {
            told.withLock { $0[way] } ?? .failure(MagicKeyNamed.Failure(description: "the child never took its way \(way)"))
        }
        func both(_ start: String) -> Result<Output, Error> {
            result(start + languages[0]).flatMap { english in result(start + languages[1]).map(english.joined) }
        }
        return (both(""), result("shift"), both("redesign-"))
    }()

    private static func compile() throws -> URL {
        let harness = MagicKeyNamedHarness.shared + SettingsNamesSamples.swift + SettingsNamesHarness.swift + ShiftWhileRecordingHarness.swift
            + SettingsNamesPartsHarness.swift + SettingsTitlesHarness.swift + SettingsAddMenusHarness.swift + SettingsFivePagesHarness.swift
            + SettingsRedesignHarness.swift + SettingsFoundRowsHarness.swift + SettingsCodePageHarness.swift
        return try MagicKeyNamed.compile("AllInOneIME", harness: harness, until: "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n")
    }

    private static func run(_ executable: URL, _ way: String) throws -> Output {
        let result = try ReviewUI076Process.run(executable, try MagicKeyNamed.arguments([chord, tilde, at]), repository: MagicKeyNamed.repository,
                                                timeout: 300) { home in
            try Data(way.utf8).write(to: home.appendingPathComponent("way"))
        }
        guard result.status == 0 else {
            let said = result.output.split(separator: "\n").filter { !$0.hasPrefix("KV\t") }.suffix(20).joined(separator: "\n")
            throw MagicKeyNamed.Failure(description: "the child failed on its way \(way) (exit \(result.status)):\n\(said)")
        }
        return Output(values: ReviewUI076Process.values(result.output),
                      lines: result.output.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
    }

    static func matches(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }

    static func names(_ text: String, _ character: String) -> Bool {
        character == "~" ? matches(text, "~(?!/)|～(?=[A-Za-z])") : matches(text, "(?<![A-Za-z0-9_.])@(?!raycast|allinoneime)")
    }

    static func written(_ text: String, with character: String) -> String {
        text.replacingOccurrences(of: "(?<![A-Za-z0-9_.])@(?!raycast|allinoneime)", with: character, options: .regularExpression)
    }

    static func withCombination(_ text: String, in language: String) -> String {
        let names = text.replacingOccurrences(of: "(?<![A-Za-z0-9_.])@(?=[A-Za-z])(?!raycast|allinoneime)", with: "", options: .regularExpression)
        return written(names, with: MagicChord.name(optionSpace, language: language))
    }
}
