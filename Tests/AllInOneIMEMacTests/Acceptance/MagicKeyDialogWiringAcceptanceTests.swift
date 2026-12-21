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

    @Test func theDialogHoldsTheTakersOfOptionSpaceAndLooksThemUpOffTheMainThread() throws {
        let dialog = try Self.dialog()
        #expect(dialog.contains("@Published var recommendedTakers: [MagicChordTaker]?"))
        let lookUp = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func lookUpRecommended()", in: dialog)))
        #expect(lookUp.contains("MagicChordStatus.queue.async"), "the lookup is not on MagicChordStatus.queue")
        #expect(lookUp.contains("RememberedChordTakers("), "the lookup does not use RememberedChordTakers")
        #expect(lookUp.contains("takers(of: MagicChord.recommended)"))
        #expect(lookUp.contains("recommendedTakers ="), "the result is not kept in recommendedTakers")
        #expect(lookUp.contains("@MainActor"), "the result is not set on the main actor")
        let queued = Self.blocks(after: "MagicChordStatus.queue.async", in: dialog)
        var outside = dialog
        for block in queued { outside = outside.replacingOccurrences(of: String(block), with: "") }
        #expect(!outside.contains("takers(of: MagicChord.recommended)"), "⌥␣'s takers are read on the main actor")
        #expect(!dialog.contains("MacChordTakers.system.takers(of: MagicChord.recommended)"), "⌥␣'s takers come from the live source alone")
    }

    @Test func theOneSuggestionIsBuiltFromTheTakersTheSavedChordAndTheShownChord() throws {
        let dialog = try Self.dialog()
        let suggestion = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "var suggestion: KeyShortcut?", in: dialog)))
        #expect(suggestion.contains("recommendedTakers"))
        #expect(suggestion.contains("MagicChord.suggestion("))
        #expect(suggestion.contains("shown:") && suggestion.contains("current: settings.config.magicChord"))
        #expect(suggestion.contains("actionKey: settings.config.actionKey"))
        var from = dialog.startIndex
        var calls = 0
        while let range = dialog.range(of: "MagicChord.suggestion(", range: from..<dialog.endIndex) {
            calls += 1
            #expect(dialog[range.lowerBound...].prefix(260).contains("shown:"), "a MagicChord.suggestion call without shown:")
            from = range.upperBound
        }
        #expect(calls == 1, "\(calls) calls of MagicChord.suggestion: the hint and the chip must share one")
    }

    @Test func aRefusedChordShowsTheHintOfTheSameSuggestionAsTheChip() throws {
        let dialog = try Self.dialog()
        let begin = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func begin(", in: dialog)))
        #expect(begin.contains(".checking(chord)"))
        #expect(begin.range(of: #"suggesting: (self\.)?suggestion\b"#, options: .regularExpression) != nil, "the verdict text does not use the dialog's suggestion")
        #expect(!begin.contains("MagicChord.suggestion("), "begin builds its own suggestion")
        #expect(begin.contains("takers(of: MagicChord.recommended)") || begin.contains("lookUpRecommended"), "begin does not look the takers of ⌥␣ up")
        #expect(begin.contains("recommendedTakers"), "begin does not keep the looked-up takers")
        #expect(begin.contains("stage == .checking(chord)"), "the verdict is not guarded by the stage")
    }

    @Test func theVerdictIsOnlyShownWhileTheStageIsStillCheckingTheChord() throws {
        let dialog = try Self.dialog()
        #expect(dialog.contains("stage == .checking(chord)"))
        let begin = try #require(MagicChordWiringAcceptanceTests.braced(after: "func begin(", in: dialog))
        #expect(begin.range(of: #"problem\.message\(chord, language: language, suggesting: (self\.)?suggestion\)"#, options: .regularExpression) != nil)
        #expect(!begin.contains("problem.message(chord, language: language)"), "a refused chord is still shown with no hint")
    }

    @Test func aRefusedCharacterNamesTheTypedCharacter() throws {
        let dialog = try Self.dialog()
        let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "func heardCharacter(", in: dialog))
        #expect(body.contains("message(typed:"))
        #expect(!body.contains("problem.message(language: language)"))
        #expect(body.contains("case let .refused("))
    }

    @Test func theVerdictOfSeveralTakersComesFromTheCoreAndIsNotJoinedByTheDialog() throws {
        let dialog = try Self.dialog()
        let checked = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func checked(", in: dialog)))
        #expect(checked.contains("MagicKeyText.takenReason("), "checked does not use MagicKeyText.takenReason: \(checked)")
        #expect(!checked.contains("takers.map"), "checked still builds a reason per taker")
        #expect(!checked.contains("MagicKeyText.sentences("), "checked still joins reasons itself")
        #expect(!checked.contains("reasons"))
        #expect(checked.contains("MagicKeyFlow.buttons(for:"), "the buttons are no longer the flow's")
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
        "popover-chord-other-taken", "popover-nothing-arrived", "popover-turn-off-failed", "card-chord-other",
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

    @Test func theRenderToolSetsTheTakersOfOptionSpaceAndTakesTheButtonsFromTheFlow() throws {
        let images = try InputMenuWritesTests.source("MagicKeyImages.swift")
        #expect(images.contains("MagicKeyFlow.buttons(for:"), "the verdict buttons are not taken from MagicKeyFlow.buttons(for:")
        #expect(images.contains("recommendedTakers"), "the shots do not set the dialog's recommendedTakers")
        #expect(images.contains("MagicChord.suggestion("))
        var from = images.startIndex
        while let range = images.range(of: "MagicChord.suggestion(", range: from..<images.endIndex) {
            #expect(images[range.lowerBound...].prefix(260).contains("shown:"), "a MagicChord.suggestion call without shown:")
            from = range.upperBound
        }
        #expect(!images.contains("buttons: [.tryAnother, .useAnyway]"), "a taken shot hard-codes both buttons")
    }

    @Test func theTakenShotsPassTheTakerAsOptionSpacesTakerOnlyWhenTheChordIsOptionSpace() throws {
        let images = try InputMenuWritesTests.source("MagicKeyImages.swift")
        #expect(images.contains("MagicChord.isRecommended("), "no shot looks at whether the taken chord is ⌥␣")
        #expect(!images.contains("check: .taken([taker]), takers: [taker])"), "the taker is always passed as ⌥␣'s taker")
    }

    @Test func theTurnOffFailedShotUsesTheCoreTextAndTheKeyboardShortcutsButton() throws {
        let images = try InputMenuWritesTests.source("MagicKeyImages.swift")
        #expect(images.contains("MagicKeyText.turnOffFailed("))
        #expect(images.contains(".keyboardShortcuts"))
    }
}
