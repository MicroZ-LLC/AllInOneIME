import Foundation
import Testing

struct MagicKeyDialogWiringAcceptanceTests {
    static func dialog() throws -> String { try InputMenuWritesTests.source("MagicKeyDialog.swift") }

    static func blocks(after marker: String, in source: String) -> [Substring] {
        var found: [Substring] = []
        var from = source.startIndex
        while let range = source.range(of: marker, range: from..<source.endIndex) {
            if let block = MagicChordWiringAcceptanceTests.braced(after: marker, in: String(source[range.lowerBound...])) { found.append(block) }
            from = range.upperBound
        }
        return found
    }

    @Test func theDialogCanTurnTheCharacterBackOn() throws {
        let dialog = try Self.dialog()
        let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "func chooseCharacter()", in: dialog))
        #expect(body.contains("settings.config.magicChord != nil"), "chooseCharacter() works with no chord")
        #expect(body.contains("settings.config.commandTriggerOn"))
        #expect(body.contains("commandTriggerOn = true"))
        #expect(body.contains("settings.save()"))
        #expect(body.contains("finished = true"))
    }

    @Test func aRefusedChordLooksUpTheRecommendedOnesTakersOffTheMainThread() throws {
        let dialog = try Self.dialog()
        let begin = try #require(MagicChordWiringAcceptanceTests.braced(after: "func begin(", in: dialog))
        let queued = Self.blocks(after: "MagicChordStatus.queue.async", in: String(begin))
        #expect(!queued.isEmpty)
        #expect(queued.contains { $0.contains("RememberedChordTakers(") && $0.contains("takers(of: MagicChord.recommended)") },
                "the takers of ⌥␣ are not looked up with RememberedChordTakers inside MagicChordStatus.queue.async")
        #expect(!begin.contains("MacChordTakers.system.takers(of: MagicChord.recommended)"), "⌥␣'s takers come from the live source alone")
        #expect(begin.contains("current: settings.config.magicChord") || begin.contains("current: current"))
        #expect(queued.contains { $0.contains("MagicChord.suggestion(actionKey:") } || begin.contains("MagicChord.suggestion(actionKey:"))
        #expect(begin.contains("suggesting:"))
        #expect(begin.contains(".checking(chord)"))
        var outside = String(begin)
        for block in queued { outside = outside.replacingOccurrences(of: String(block), with: "") }
        #expect(!outside.contains("takers(of: MagicChord.recommended)"), "⌥␣'s takers are read on the main actor")
    }

    @Test func theVerdictIsOnlyShownWhileTheStageIsStillCheckingTheChord() throws {
        let dialog = try Self.dialog()
        #expect(dialog.contains("stage == .checking(chord)"))
        let begin = try #require(MagicChordWiringAcceptanceTests.braced(after: "func begin(", in: dialog))
        #expect(begin.contains("problem.message(chord, language: language, suggesting:"))
        #expect(!begin.contains("problem.message(chord, language: language)"), "a refused chord is still shown with no hint")
    }

    @Test func aRefusedCharacterNamesTheTypedCharacter() throws {
        let dialog = try Self.dialog()
        let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "func heardCharacter(", in: dialog))
        #expect(body.contains("message(typed:"))
        #expect(!body.contains("problem.message(language: language)"))
        #expect(body.contains("case let .refused("))
    }

    @Test func severalTakersReasonsAreJoinedByTheSentenceRule() throws {
        let dialog = try Self.dialog()
        #expect(dialog.contains("MagicKeyText.sentences("))
        #expect(!dialog.contains("reasons.joined(separator: \" \")"))
    }

    @Test func theDialogKeepsAskingTheSystemOnlyOffTheMainThread() throws {
        let dialog = try Self.dialog()
        #expect(!dialog.contains("DispatchQueue.main.sync") && !dialog.contains("waitUntilExit"))
    }
}

struct MagicKeyImagesWiringAcceptanceTests {
    static let states = [
        "card-character", "card-chord", "card-chord-none", "card-chord-taken", "card-none-taken",
        "popover-character", "popover-chord", "popover-chord-other", "popover-none", "popover-recording-character",
        "popover-recording-chord", "popover-character-refused", "popover-taken", "popover-taken-app",
        "popover-command-letter", "popover-option-letter", "popover-control-letter", "popover-refused-no-hint",
    ]

    @Test func theRenderToolShootsEveryStateOfTheSpec() throws {
        let images = try InputMenuWritesTests.source("MagicKeyImages.swift")
        for state in Self.states { #expect(images.contains("\"\(state)\""), "MagicKeyImages.swift doesn't render \(state)") }
        #expect(images.contains("720"))
        #expect(images.contains("fittingSize") || images.contains("sizeThatFits"), "the popovers are not rendered at their fitting size")
    }

    @Test func theRenderToolBuildsTheChordsOfTheLetterStates() throws {
        let images = try InputMenuWritesTests.source("MagicKeyImages.swift")
        #expect(images.contains("⌥F5") || images.contains("0x60"), "no ⌥F5 chord for popover-chord-other")
        #expect(images.contains("⌃A") || images.contains("0x00"), "no ⌃A chord for popover-control-letter")
    }
}
