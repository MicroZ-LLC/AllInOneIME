import AllInOneIMECore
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

    static let kept = saved(character: "~", chord: "⌥F5").merging(["check": "taken", "fileUntouched": "true"]) { $1 }

    @Test func thePopoverListensAsSoonAsItOpensAndASymbolReplacesTheCombinationIsSavedAndClosesIt() throws {
        let report = try Self.report()
        Self.expect(Self.kept.merging(["stage": "idle"]) { $1 }, at: "character.before", in: report)
        Self.expect(Self.kept.merging(["stage": "recording", "finished": "false"]) { $1 }, at: "character.opened", in: report)
        Self.expect(Self.saved(character: "#", chord: "nil").merging(["check": "nil", "stage": "idle", "finished": "true", "characterOpens": "true"]) { $1 },
                    at: "character.recorded", in: report)
    }

    @Test func aSymbolTypedWithOptionIsTheCharacter() throws {
        Self.expect(Self.saved(character: "#", chord: "nil").merging(["stage": "idle", "finished": "true"]) { $1 }, at: "option.recorded", in: try Self.report())
    }

    @Test func theStoredCharacterReplacesTheCombinationToo() throws {
        Self.expect(Self.saved(character: "~", chord: "nil").merging(["check": "nil", "stage": "idle", "finished": "true"]) { $1 },
                    at: "stored.recorded", in: try Self.report())
    }

    @Test func choosingTheKeyInUseSavesNothingAndCloses() throws {
        let report = try Self.report()
        Self.expect(Self.saved(character: "~", chord: "nil").merging(["stage": "idle", "finished": "true", "fileUntouched": "true"]) { $1 },
                    at: "sameCharacter.recorded", in: report)
        Self.expect(Self.saved(character: "#", chord: "⌥F5").merging(["stage": "idle", "finished": "true", "fileUntouched": "true"]) { $1 },
                    at: "sameCombination.recorded", in: report)
    }

    @Test func aRefusedKeySaysWhyAndPickAnotherListensAgain() throws {
        let report = try Self.report()
        Self.expect(Self.kept.merging(["stage": "refused", "finished": "false"]) { $1 }, at: "refused.typed", in: report)
        let words = try #require(report["refused.look.words"])
        #expect(words.contains("“a” can't be used."), "\(words)")
        #expect(!words.contains(Self.line), "the line under the field stays beside the message: \(words)")
        Self.expect(Self.kept.merging(["stage": "recording", "finished": "false"]) { $1 }, at: "refused.another", in: report)
        Self.expect(Self.saved(character: "#", chord: "nil"), at: "refused.recorded", in: report)
    }

    @Test func escChangesNothingAndCloses() throws {
        Self.expect(Self.kept.merging(["stage": "idle", "finished": "true"]) { $1 }, at: "escape.pressed", in: try Self.report())
    }

    @Test func aClickElsewhereStopsListeningAndAClickOnTheFieldListensAgain() throws {
        let report = try Self.report()
        Self.expect(["stage": "recording"], at: "elsewhere.opened", in: report)
        for step in ["clicked", "typed"] {
            Self.expect(Self.kept.merging(["stage": "idle", "finished": "false"]) { $1 }, at: "elsewhere.\(step)", in: report)
        }
        Self.expect(Self.kept.merging(["stage": "recording"]) { $1 }, at: "elsewhere.again", in: report)
        Self.expect(Self.saved(character: "#", chord: "nil"), at: "elsewhere.recorded", in: report)
    }

    @Test func theClickElsewhereIsATapOnThePopoversBackground() throws {
        let popover = try MagicKeyPopoverWiringAcceptanceTests.popover()
        let tap = try #require(MagicChordWiringAcceptanceTests.braced(after: ".contentShape(Rectangle()).onTapGesture", in: popover))
        #expect(tap.contains("dialog.cancelRecording()"), "\(tap)")
    }

    @Test func aKeptMessageDoesNotListenByItselfWhenThePopoverOpensAgain() throws {
        let report = try Self.report()
        for step in ["opened", "closed", "reopened", "typed"] {
            Self.expect(Self.kept.merging(["stage": "verdict"]) { $1 }, at: "kept.\(step)", in: report)
        }
        Self.expect(Self.kept.merging(["stage": "recording"]) { $1 }, at: "kept.clicked", in: report)
    }

    @Test func aRefusedCombinationIsForgottenWhenThePopoverClosesSoItListensAgain() throws {
        let report = try Self.report()
        for (step, stage) in [("refused", "verdict"), ("closed", "idle"), ("reopened", "recording")] {
            Self.expect(Self.kept.merging(["stage": stage, "finished": "false"]) { $1 }, at: "unsaved.\(step)", in: report)
        }
    }

    @Test func aRecordedOrRecommendedCombinationReplacesTheCharacterIsSavedAndChecked() throws {
        let report = try Self.report()
        Self.expect(Self.saved(character: "#", chord: "nil").merging(["check": "nil"]) { $1 }, at: "combination.before", in: report)
        let closed = ["characterOpens": "false", "stage": "idle", "finished": "true"]
        Self.expect(Self.saved(character: "#", chord: "⌥F5").merging(closed) { $1 }, at: "combination.recorded", in: report)
        Self.expect(Self.saved(character: "#", chord: "⌥␣").merging(closed) { $1 }, at: "recommended.saved", in: report)
        for step in ["combination.recorded", "recommended.saved"] {
            let check = try #require(report["\(step).check"])
            #expect(check != "nil", "\(step): the combination was not checked again")
        }
    }

    @Test func useAnywayReplacesTheCharacterAndTheVerdictAloneDoesNot() throws {
        let report = try Self.report()
        Self.expect(Self.saved(character: "#", chord: "nil").merging(["stage": "verdict", "characterOpens": "true", "finished": "false"]) { $1 },
                    at: "anyway.asked", in: report)
        Self.expect(Self.saved(character: "#", chord: "⌥␣").merging(["stage": "idle", "characterOpens": "false", "finished": "true"]) { $1 },
                    at: "anyway.saved", in: report)
    }

    static let line = "A symbol works at line start, a key combination anywhere."

    @Test(arguments: ["listening", "idle"])
    func thePopoverHasOneFieldTheChipAndTheLineUnderIt(_ way: String) throws {
        let report = try Self.report()
        for (state, chip) in [("character", true), ("combination", true), ("recommended", false), ("taken", false)] {
            let buttons = try #require(report["\(way).\(state).buttons"], "no buttons told").components(separatedBy: "|")
            #expect(buttons.count == (chip ? 2 : 1) && buttons.first == "Magic key", "\(way), \(state): \(buttons)")
            Self.expect(["chip": "\(chip)", "accent": "\(way == "listening")"], at: "\(way).\(state)", in: report)
            let words = try #require(report["\(way).\(state).words"])
            #expect(words.contains(Self.line), "\(way), \(state): \(words)")
            for gone in ["CHARACTER", "KEY COMBINATION", "Character", "Key combination", "Esc", "Remove"] {
                #expect(!words.contains(gone), "\(way), \(state) still says \(gone): \(words)")
            }
        }
    }

    @Test(arguments: ["listening", "idle"])
    func voiceOverHearsTheKeyInUseAndHowToChangeIt(_ way: String) throws {
        let report = try Self.report()
        for (state, value) in [("character", "tilde"), ("combination", "⌥F5"), ("recommended", "⌥Space")] {
            Self.expect(["value": value, "hint": "Click, then press the new magic key"], at: "\(way).\(state)", in: report)
        }
    }

    @Test func theFieldDrawsTheKeyInUseOnlyWhileItDoesNotListen() throws {
        let report = try Self.report()
        Self.expect(["character": "true", "characterBesideACombination": "false", "combination": "true"], at: "draws.idle", in: report)
        Self.expect(["character": "false", "characterBesideACombination": "false", "combination": "false"], at: "draws.listening", in: report)
    }

    @Test(arguments: ["en", "zh", "zh-Hant", "de", "es", "fr", "ja", "ko", "pt-BR"])
    func theListeningFieldAndTheChipFitOneRowInEveryLanguage(_ language: String) throws {
        let report = try Self.report(), row = report["row.\(language)"]
        if language != "en" { #expect(report["row.\(language).recommended"] != "Recommended", "the row is not drawn in \(language)") }
        #expect(row == "fits", "\(row ?? "not told")")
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
        #expect(free.contains("What Magic key does") && free.contains("Change"), "\(free)")
        #expect(!free.contains("doesn't work") && !free.contains("translate") && !free.contains("line start") && !free.contains("works too"), "\(free)")
    }
}

enum MagicKeyOnlyOneChild {
    struct Failure: Error, CustomStringConvertible { let description: String }

    static let repository = ReviewUI076AppChild.repository
    static let report: Result<[String: String], Error> = Result { try run([]) }
    static let places: Result<[String: String], Error> = Result { try run(["places"]) }
    static let keys: Result<[String: String], Error> = Result { try run(["keys"]) }

    private static let executable: Result<URL, Error> = Result {
        try compile(MagicKeyOnlyOneHarness.swift + MagicKeyCardPlacesHarness.swift + MagicKeyTakenKeysHarness.swift, name: "magickey-only-one")
    }

    private static func run(_ arguments: [String]) throws -> [String: String] {
        let result = try ReviewUI076Process.run(try executable.get(), arguments, repository: repository, timeout: 120)
        guard result.status == 0 else { throw Failure(description: "the child failed (\(result.status)):\n\(result.output.suffix(4000))") }
        return ReviewUI076Process.values(result.output)
    }

    static func compile(_ harness: String, name: String) throws -> URL {
        let fm = FileManager.default
        let scratch = TestScratch.temporary("\(name)-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        let sources = repository.appendingPathComponent("Sources/AllInOneIME")
        let main = try String(contentsOf: sources.appendingPathComponent("main.swift"), encoding: .utf8)
        let dispatch = "\nlet arguments = Array(CommandLine.arguments.dropFirst())\n"
        guard let cut = main.range(of: dispatch) else { throw Failure(description: "main.swift: no dispatch line") }
        let mainFile = scratch.appendingPathComponent("main.swift")
        try ("import SwiftUI\n" + String(main[..<cut.upperBound]) + harness).write(to: mainFile, atomically: true, encoding: .utf8)
        let others = try fm.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && $0.lastPathComponent != "main.swift" }.map(\.path).sorted()
        let executable = scratch.appendingPathComponent(name)
        let swift = try SourceCompiler.compile(repository: repository, sources: [mainFile.path] + others, executable: executable, timeout: 900)
        guard swift.status == 0 else {
            let errors = swift.output.split(separator: "\n").filter { $0.contains("error:") }.joined(separator: "\n")
            throw Failure(description: "compiling Sources/AllInOneIME with the harness:\n\(errors.isEmpty ? swift.output : errors)")
        }
        try addTranslations(beside: executable)
        return executable
    }

    private static func addTranslations(beside executable: URL) throws {
        var tables: [String: [String: String]] = [:]
        let name = "Resources/Localizable.xcstrings"
        for catalog in [repository.appendingPathComponent(name), try CoreCheckout.file(name)] {
            let data = try Data(contentsOf: catalog)
            for (language, table) in try StringCatalog.tables(from: data) { tables[language, default: [:]].merge(table) { own, _ in own } }
        }
        for (language, table) in tables {
            let folder = executable.deletingLastPathComponent().appendingPathComponent("\(language).lproj")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: table, format: .binary, options: 0)
                .write(to: folder.appendingPathComponent("Localizable.strings"))
        }
    }
}
