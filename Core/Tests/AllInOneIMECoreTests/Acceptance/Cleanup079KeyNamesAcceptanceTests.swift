import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests for the UI cleanup of 0.7.9, round 1, requirement R11 (from the review of group A), written by a
// separate agent (AGENTS.md rule 11): the implementer never edits this file; if a test looks wrong, say so in the PR.
//
// R11. The generator Core/Scripts/key-names.py (it writes Session/PanelModel+KeyNames.swift from the catalog's
// translations of the names in `PanelModel.keyNames`; `make strings` runs it, `make strings-check` verifies it) never
// turns an ordinary word into a key name. Were the catalog to gain an entry such as "Delete" (one of `keyNames`) whose
// one-word translations ("刪除", "削除", "supprimer", "löschen") are words that footers use after a key, footers would draw
// them as keycaps. A generated key name that appears in a footer of its language as a word after a key (not as a key, in
// the place where English has that key) makes the generator's check fail with a message naming the word, and such a name
// is not generated.
//
// How it is seen:
// 1. The script itself, run (python3, as `make strings` runs it) on a copy of the core's layout in a folder of the test's
//    (Core/Scripts/key-names.py, Core/Resources/Localizable.xcstrings, Core/Sources/AllInOneIMECore/Session/PanelModel.swift
//    and the generated file; the script finds them from its own place): with today's catalog it writes the file the
//    repository has and `--check` passes (must not change); with the catalog plus an entry "Delete" translated, in each
//    language, as the word that language's footer "⌫ delete · Esc close" says after ⌫, `--check` fails naming each of
//    those words, and the file written holds none of them.
// 2. Over the repository's catalog and generated list: no name of `PanelModel.translatedKeyNames` is a word after a key in
//    any footer of the catalog (a footer as Cleanup079ReviewAcceptanceTests reads them).
// The real files are never written: only the test's copies.
@Suite(.serialized)
struct Cleanup079KeyNamesAcceptanceTests {
    static let core = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let script = "Scripts/key-names.py"
    static let catalog = "Resources/Localizable.xcstrings"
    static let model = "Sources/AllInOneIMECore/Session/PanelModel.swift"
    static let generated = "Sources/AllInOneIMECore/Session/PanelModel+KeyNames.swift"

    /// Whether python3 is on the PATH, as `Available` tells what a platform has: the tests that run key-names.py need it.
    /// The script is a developer and lint tool (`make strings` writes with it, `make strings-check` runs its check in
    /// the lint job), and the Linux image the core's tests run in has no Python; there those tests don't run, and the
    /// check of the repository's own catalog (`noGeneratedKeyNameIsAWordAfterAKeyInAFooter`, Swift alone) still does.
    static let python3: Bool = {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin"
        return path.split(separator: ":").contains {
            FileManager.default.isExecutableFile(atPath: URL(fileURLWithPath: String($0)).appendingPathComponent("python3").path)
        }
    }()
    static let noPython = "python3 isn't on the PATH (the Linux test image has none): key-names.py is checked by the lint job's make strings-check"

    struct Run {
        var status: Int32
        var output: String
    }

    /// A copy of the core's layout with `catalog` (JSON) as its catalog; the folder holding "Core".
    static func layout(catalog: Data) throws -> URL {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("cleanup079-keynames-\(UUID().uuidString)", isDirectory: true)
        let copy = root.appendingPathComponent("Core", isDirectory: true)
        for path in [script, model, generated] {
            let target = copy.appendingPathComponent(path)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: core.appendingPathComponent(path), to: target)
        }
        let catalogCopy = copy.appendingPathComponent(Self.catalog)
        try fm.createDirectory(at: catalogCopy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try catalog.write(to: catalogCopy)
        return root
    }

    /// The copy's key-names.py run with `arguments` by python3.
    static func run(_ root: URL, _ arguments: [String]) throws -> Run {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", root.appendingPathComponent("Core").appendingPathComponent(script).path] + arguments
        process.currentDirectoryURL = root
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Run(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }

    static func realCatalog() throws -> Data { try Data(contentsOf: core.appendingPathComponent(catalog)) }

    /// The word each language's footer "%@ delete · Esc close" says after ⌫ (one word: "削除", "supprimer" …).
    static func wordsAfterBackspace() throws -> [String: String] {
        let root = try #require(try JSONSerialization.jsonObject(with: realCatalog()) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: Any])
        let entry = try #require(strings["%@ delete · Esc close"] as? [String: Any], "the premise: the footer \"⌫ delete · Esc close\"")
        var words: [String: String] = [:]
        for (language, value) in entry["localizations"] as? [String: Any] ?? [:] {
            guard let text = ((value as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String else { continue }
            let first = text.components(separatedBy: " · ")[0].split(separator: " ").map(String.init)
            if first.count == 2 { words[language] = first[1] }
        }
        return words
    }

    // MARK: - 1. The script

    /// Must not change: today's catalog gives the file the repository has, and the check passes.
    @Test(.enabled(if: Self.python3, Comment(rawValue: Self.noPython)))
    func withTodaysCatalogTheScriptWritesTheSameFileAndItsCheckPasses() throws {
        let root = try Self.layout(catalog: Self.realCatalog())
        defer { try? FileManager.default.removeItem(at: root) }
        let check = try Self.run(root, ["--check"])
        #expect(check.status == 0, "--check on today's catalog: \(check.output)")
        let write = try Self.run(root, [])
        #expect(write.status == 0, "\(write.output)")
        let written = try String(contentsOf: root.appendingPathComponent("Core").appendingPathComponent(Self.generated), encoding: .utf8)
        let repository = try String(contentsOf: Self.core.appendingPathComponent(Self.generated), encoding: .utf8)
        #expect(written == repository, "written:\n\(written)")
    }

    @Test(.enabled(if: Self.python3, Comment(rawValue: Self.noPython)))
    func aKeyNameThatIsAFootersWordFailsTheCheckAndIsNotGenerated() throws {
        let words = try Self.wordsAfterBackspace()
        try #require(words.count >= 5, "the premise: the languages' words after ⌫: \(words)")
        // The catalog with an entry "Delete" (a name of `keyNames`), each language's translation that word.
        var root = try #require(try JSONSerialization.jsonObject(with: Self.realCatalog()) as? [String: Any])
        var strings = try #require(root["strings"] as? [String: Any])
        try #require(strings["Delete"] == nil, "the premise: the core's catalog has no entry \"Delete\" today")
        strings["Delete"] = [
            "comment": "删除",
            "localizations": words.mapValues { ["stringUnit": ["state": "translated", "value": $0]] },
        ] as [String: Any]
        root["strings"] = strings
        let catalog = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        let folder = try Self.layout(catalog: catalog)
        defer { try? FileManager.default.removeItem(at: folder) }

        let check = try Self.run(folder, ["--check"])
        #expect(check.status != 0, "--check passes with \"Delete\" translated as footers' words: \(check.output)")
        for (language, word) in words.sorted(by: { $0.key < $1.key }) {
            #expect(check.output.contains(word), "--check doesn't name \(language)'s \"\(word)\": \(check.output)")
        }
        _ = try Self.run(folder, [])
        let written = (try? String(contentsOf: folder.appendingPathComponent("Core").appendingPathComponent(Self.generated), encoding: .utf8)) ?? ""
        for (language, word) in words.sorted(by: { $0.key < $1.key }) {
            #expect(!written.contains("\"\(word)\""), "\(language)'s \"\(word)\" generated as a key name:\n\(written)")
        }
        // Must not change: the real key names are still generated beside them.
        for name in ["Espace", "スペース", "空白鍵"] { #expect(written.contains("\"\(name)\""), "\(name) not generated:\n\(written)") }
    }

    /// Addendum after the review of group B: "the generator reads every footer (an entry whose English has " · " and a
    /// part that starts with a key), not only those with Esc". The catalog plus a footer with no Esc ("Space pick · ⌫
    /// erase") whose translations say, after ⌫, a word of their own that no other footer has, and an entry "Delete"
    /// translated as that word: the check fails naming it, and it isn't generated.
    @Test(.enabled(if: Self.python3, Comment(rawValue: Self.noPython)))
    func aClashInAFooterWithoutEscIsCaughtToo() throws {
        let languages = ["de", "es", "fr", "ja", "ko", "pt-BR", "zh-Hant"]
        let words = Dictionary(uniqueKeysWithValues: languages.map { ($0, "qqerase" + $0.replacingOccurrences(of: "-", with: "").lowercased()) })
        var root = try #require(try JSONSerialization.jsonObject(with: Self.realCatalog()) as? [String: Any])
        var strings = try #require(root["strings"] as? [String: Any])
        try #require(strings["Delete"] == nil && strings["Space pick · ⌫ erase"] == nil, "the premise: neither entry is in the core's catalog")
        for word in words.values {
            try #require(!String(decoding: try Self.realCatalog(), as: UTF8.self).contains(word), "the premise: \(word) is new")
        }
        func unit(_ value: String) -> [String: Any] { ["stringUnit": ["state": "translated", "value": value]] }
        strings["Delete"] = ["comment": "删除", "localizations": words.mapValues(unit)] as [String: Any]
        strings["Space pick · ⌫ erase"] = [
            "comment": "空格 选 · ⌫ 擦掉",
            "localizations": words.mapValues { unit("Space pick · ⌫ " + $0) },
        ] as [String: Any]
        root["strings"] = strings
        let catalog = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        let folder = try Self.layout(catalog: catalog)
        defer { try? FileManager.default.removeItem(at: folder) }

        let check = try Self.run(folder, ["--check"])
        #expect(check.status != 0, "--check passes with \"Delete\" translated as a word of a footer without Esc: \(check.output)")
        for (language, word) in words.sorted(by: { $0.key < $1.key }) {
            #expect(check.output.contains(word), "--check doesn't name \(language)'s \"\(word)\": \(check.output)")
        }
        _ = try Self.run(folder, [])
        let written = (try? String(contentsOf: folder.appendingPathComponent("Core").appendingPathComponent(Self.generated), encoding: .utf8)) ?? ""
        for (language, word) in words.sorted(by: { $0.key < $1.key }) {
            #expect(!written.contains("\"\(word)\""), "\(language)'s \"\(word)\" generated as a key name:\n\(written)")
        }
    }

    // MARK: - 2. Today's generated list against today's footers

    @Test func noGeneratedKeyNameIsAWordAfterAKeyInAFooter() throws {
        let footers = try Cleanup079ReviewAcceptanceTests.footers()
        try #require(footers.count > 30, "the premise: the catalog's footers")
        try #require(!PanelModel.translatedKeyNames.isEmpty)
        var clashes: [String] = []
        for footer in footers {
            let english = Cleanup079ReviewAcceptanceTests.parts(footer.english)
            for (language, text) in footer.languages {
                let translated = Cleanup079ReviewAcceptanceTests.parts(text)
                guard translated.count == english.count else { continue }
                for (index, part) in english.enumerated() {
                    let length = Cleanup079ReviewAcceptanceTests.englishKeys(part).length
                    let tokens = translated[index].split(separator: " ")
                    for token in tokens.dropFirst(min(length, tokens.count)) where PanelModel.translatedKeyNames.contains(token) {
                        clashes.append("\(language): \"\(token)\" is a word after a key in \"\(text)\"")
                    }
                }
            }
        }
        #expect(clashes.isEmpty, "\(clashes.joined(separator: "\n"))")
    }
}
