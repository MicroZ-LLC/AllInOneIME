import Foundation
import Testing

@Suite(.serialized)
struct MagicKeyOnlyOneAcceptanceTests {
    typealias Values = [String: String]

    static func report() throws -> Values { try MagicKeyOnlyOneChild.report.get() }

    static func expect(_ wanted: Values, at step: String, in report: Values, sourceLocation: SourceLocation = #_sourceLocation) {
        for (key, value) in wanted.sorted(by: { $0.key < $1.key }) {
            let found = report["\(step).\(key)"]
            #expect(found == value, "\(step): \(key) is \(found ?? "not told"), wanted \(value)", sourceLocation: sourceLocation)
        }
    }

    static func saved(character: String, chord: String) -> Values {
        ["character": character, "chord": chord, "uiChord": chord, "fileCharacter": character, "fileChord": chord]
    }

    @Test func recordingACharacterReplacesTheCombinationSavesAndChecksAgain() throws {
        let report = try Self.report()
        Self.expect(Self.saved(character: "~", chord: "⌥F5").merging(["check": "taken"]) { $1 }, at: "character.before", in: report)
        Self.expect(["stage": "recordingCharacter"], at: "character.clicked", in: report)
        Self.expect(Self.saved(character: "#", chord: "nil").merging(["check": "nil", "stage": "idle", "finished": "true"]) { $1 },
                    at: "character.recorded", in: report)
    }

    @Test func recordingTheStoredCharacterReplacesTheCombinationToo() throws {
        Self.expect(Self.saved(character: "~", chord: "nil").merging(["check": "nil", "stage": "idle"]) { $1 }, at: "same.recorded", in: try Self.report())
    }

    @Test(arguments: ["escape", "elsewhere"])
    func cancellingTheCharacterChangesNothing(_ way: String) throws {
        let report = try Self.report()
        Self.expect(["stage": "recordingCharacter"], at: "\(way).clicked", in: report)
        Self.expect(Self.saved(character: "~", chord: "⌥F5").merging(["check": "taken", "stage": "idle", "finished": "false", "fileUntouched": "true"]) { $1 },
                    at: "\(way).cancelled", in: report)
    }

    @Test func aRefusedCharacterLeavesTheCombinationInUse() throws {
        Self.expect(Self.saved(character: "~", chord: "⌥F5").merging(["stage": "characterRefused", "fileUntouched": "true"]) { $1 },
                    at: "refused.typed", in: try Self.report())
    }

    @Test func aRecordedOrRecommendedCombinationReplacesTheCharacterAndIsSaved() throws {
        let report = try Self.report()
        Self.expect(Self.saved(character: "#", chord: "nil"), at: "combination.before", in: report)
        Self.expect(Self.saved(character: "#", chord: "⌥F5").merging(["characterOpens": "false", "finished": "true"]) { $1 }, at: "combination.recorded", in: report)
        Self.expect(Self.saved(character: "#", chord: "⌥␣").merging(["characterOpens": "false"]) { $1 }, at: "recommended.saved", in: report)
    }

    @Test func useAnywayReplacesTheCharacterAndTheVerdictAloneDoesNot() throws {
        let report = try Self.report()
        Self.expect(Self.saved(character: "#", chord: "nil").merging(["stage": "verdict", "characterOpens": "true"]) { $1 }, at: "anyway.asked", in: report)
        Self.expect(Self.saved(character: "#", chord: "⌥␣").merging(["stage": "idle", "characterOpens": "false"]) { $1 }, at: "anyway.saved", in: report)
    }

    @Test func removingTheCombinationBringsTheLastCharacterBack() throws {
        let report = try Self.report()
        Self.expect(Self.saved(character: "#", chord: "⌥F5").merging(["check": "taken"]) { $1 }, at: "remove.before", in: report)
        Self.expect(Self.saved(character: "#", chord: "nil").merging(["check": "nil", "characterOpens": "true"]) { $1 }, at: "remove.removed", in: report)
        Self.expect(["tileValue": report["look.character#.tileValue"] ?? "no value", "tileSelected": "true"], at: "look.removed", in: report)
    }

    @Test func thePopoverOffersNoNoneChoice() throws {
        let report = try Self.report()
        for state in ["character", "combination"] {
            let buttons = try #require(report["look.\(state).buttons"], "no buttons told").components(separatedBy: "|")
            #expect(buttons.contains("Character") && buttons.contains("Key combination"), "\(state): \(buttons)")
            #expect(!buttons.contains("None"), "\(state): \(buttons)")
        }
    }

    @Test func theCharacterTileIsSelectedWithTheAccentOnlyWhileTheCharacterIsInUse() throws {
        let report = try Self.report()
        Self.expect(["tileSelected": "true", "tileAccent": "true", "fieldSelected": "false", "fieldAccent": "false", "fieldValue": "None"], at: "look.character", in: report)
        #expect(report["look.character.tileValue"]?.isEmpty == false && report["look.character.tileValue"] != "None", "\(report["look.character.tileValue"] ?? "not told")")
        Self.expect(["tileSelected": "false", "tileAccent": "false", "tileValue": "None"], at: "look.combination", in: report)
        #expect(report["look.character.tileFill"] != report["look.combination.tileFill"], "the tile has no tint of its own while it is in use")
    }

    @Test func theCombinationFieldIsSelectedWithTheAccentOnlyWhileTheCombinationIsInUse() throws {
        let report = try Self.report()
        Self.expect(["fieldSelected": "true", "fieldAccent": "true"], at: "look.combination", in: report)
        #expect(report["look.combination.fieldValue"]?.isEmpty == false && report["look.combination.fieldValue"] != "None", "\(report["look.combination.fieldValue"] ?? "not told")")
        #expect(report["look.combination.fieldFill"] != report["look.character.fieldFill"], "the field has no tint of its own while it is in use")
    }

    @Test func theFieldIsNeverSelectedWhileEitherPartRecordsAndTheTileNotWhileItRecords() throws {
        let report = try Self.report()
        for state in ["characterRecordingCharacter", "characterRecordingCombination", "combinationRecordingCharacter", "combinationRecordingCombination"] {
            Self.expect(["fieldSelected": "false"], at: "look.\(state)", in: report)
        }
        for state in ["characterRecordingCharacter", "combinationRecordingCharacter"] {
            Self.expect(["tileSelected": "false", "fieldAccent": "false"], at: "look.\(state)", in: report)
        }
    }

    @Test func theTileDrawsTheCharacterOnlyWhileItIsInUse() throws {
        let report = try Self.report()
        Self.expect(["characterShows": "true", "combinationShows": "false"], at: "tile", in: report)
    }

    @Test func theUnusedPartSaysClickToRecordInTheTileAndTheField() throws {
        let popover = try MagicKeyPopoverWiringAcceptanceTests.popover()
        let label = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func tileLabel(", in: popover)))
        #expect(label.contains("MagicKeyPopoverText.atLineStart") && label.contains("MagicKeyPopoverText.press)"), "\(label)")
        #expect(try MagicKeyPopoverWiringAcceptanceTests.field().contains("MagicKeyPopoverText.press)"))
    }

    @Test func theCardNeverNamesTheCharacterWhileACombinationIsInUse() throws {
        let report = try Self.report()
        Self.expect(["characterShows": "true", "combinationShows": "false", "takenShows": "false"], at: "card", in: report)
    }

    @Test func aTakenCombinationsCardSaysOnlyThatTheMagicKeyDoesNotWork() throws {
        let report = try Self.report()
        let taken = try #require(report["card.takenText"])
        #expect(taken.contains("so the magic key doesn't work. Click Change."), "\(taken)")
        #expect(!taken.contains("line start") && !taken.contains("still works") && !taken.contains("translate"), "\(taken)")
        let free = try #require(report["card.combinationText"])
        #expect(free.contains("translate") && !free.contains("line start") && !free.contains("works too"), "\(free)")
    }
}

enum MagicKeyOnlyOneChild {
    struct Failure: Error, CustomStringConvertible { let description: String }

    static let repository = ReviewUI076AppChild.repository
    static let report: Result<[String: String], Error> = Result { try run() }

    private static func run() throws -> [String: String] {
        let result = try ReviewUI076Process.run(try compile(), [], repository: repository, timeout: 60)
        guard result.status == 0 else { throw Failure(description: "the child failed (\(result.status)):\n\(result.output.suffix(4000))") }
        return ReviewUI076Process.values(result.output)
    }

    private static func compile() throws -> URL {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("magickey-only-one-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try ("import SwiftUI\n" + String(main[..<cut.upperBound]) + MagicKeyOnlyOneHarness.swift).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent("magickey-only-one")
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others, executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }.joined(separator: "\n")
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(errors.isEmpty ? swift.output : errors)")
        }
        return executable
    }
}
