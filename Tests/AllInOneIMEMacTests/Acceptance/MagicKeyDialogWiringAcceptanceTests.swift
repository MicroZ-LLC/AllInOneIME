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
        #expect(lookUp.contains("chordTakers.takers(of: MagicChord.recommended)"), "the lookup does not ask the injected chordTakers: \(lookUp)")
        #expect(!lookUp.contains("RememberedChordTakers"), "the lookup still uses RememberedChordTakers")
        #expect(lookUp.contains("recommendedTakers ="), "the result is not kept in recommendedTakers")
        #expect(lookUp.contains("@MainActor"), "the result is not set on the main actor")
        let queued = Self.blocks(after: "MagicChordStatus.queue.async", in: dialog)
        var outside = dialog
        for block in queued { outside = outside.replacingOccurrences(of: String(block), with: "") }
        #expect(!outside.contains("takers(of: MagicChord.recommended)"), "⌥␣'s takers are read on the main actor")
        #expect(!outside.contains("takers(of: chord)"), "a chord's takers are read on the main actor")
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

    @Test func aRefusedChordIsAVerdictAtOnceWithTheReasonAlone() throws {
        let dialog = try Self.dialog()
        let begin = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func begin(", in: dialog)))
        #expect(begin.contains("stage = .verdict("), "begin does not set the verdict at once: \(begin)")
        #expect(begin.contains("problem.message(chord, language: language)"), "the verdict text is not the reason alone: \(begin)")
        #expect(begin.contains("MagicKeyFlow.buttons(for: .refused(problem))"), "the refused verdict's buttons are not the flow's: \(begin)")
        #expect(!begin.contains("suggestion") && !begin.contains("suggesting"), "begin still builds a hint: \(begin)")
        #expect(!begin.contains("lookUpRecommended") && !begin.contains("afterLookUp"), "a refused chord still waits for the lookup: \(begin)")
    }

    @Test func theTakenVerdictIsOnlyShownWhileTheStageIsStillCheckingTheChord() throws {
        let dialog = try Self.dialog()
        #expect(dialog.contains("stage == .checking(chord)"))
        let begin = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func begin(", in: dialog)))
        #expect(begin.contains("stage = .checking(chord)") && begin.contains("chordTakers.takers(of: chord)"), "\(begin)")
    }

    @Test func theDeadPartsOfTheDialogAreGone() throws {
        let dialog = try Self.dialog()
        for gone in ["frozen", "afterLookUp", "saveAndGuide", "UnseenChordStore", "UserDefaultsUnseenChordStore", "RememberedChordTakers",
                     "suggesting:", "modifier", "unseenChord", "savedGuidance", "saveOnly", "evidence"] {
            #expect(!dialog.contains(gone), "MagicKeyDialog.swift still says \(gone)")
        }
    }

    @Test func theTakersLookupIsInjectedAndUsedForTheRecommendedChordTheRecordedChordAndTheTurnOff() throws {
        let dialog = try Self.dialog()
        #expect(dialog.contains("init(settings: SettingsModel, chordTakers: any MagicChordTakers = MacChordTakers.system)"), "the injected init is missing")
        #expect(dialog.contains("private let chordTakers: any MagicChordTakers"))
        #expect(dialog.components(separatedBy: "MacChordTakers.system").count - 1 == 1, "MacChordTakers.system is used outside the init's default")
        let turnOff = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func turnOff(", in: dialog)))
        #expect(turnOff.contains("chordTakers.takers(of: chord)"), "the turn-off does not ask what still takes the chord: \(turnOff)")
        #expect(turnOff.contains("MagicChordStatus.queue.async"))
        let begin = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func begin(", in: dialog)))
        #expect(begin.contains("MagicChordStatus.queue.async"), "the recorded chord's takers are not read off the main thread")
    }

    @Test func nothingArrivedUsesTheCoreTextAndHidesTheChip() throws {
        let dialog = try Self.dialog()
        let unknown = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func showUnknown(", in: dialog)))
        #expect(unknown.contains("MagicKeyText.nothingArrived(language: language)"), "\(unknown)")
        #expect(unknown.contains("chord: nil") && unknown.contains("buttons: [.tryAnother]"), "\(unknown)")
        let suggestion = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "var suggestion: KeyShortcut?", in: dialog)))
        #expect(suggestion.contains(".verdict"), "the suggestion does not look at a verdict: \(suggestion)")
        #expect(suggestion.range(of: #"chord\s*==\s*nil|chord\s*!=\s*nil|\.chord\b"#, options: .regularExpression) != nil,
                "the suggestion is not nil for a verdict with no chord: \(suggestion)")
    }

    @Test func aFailedTurnOffIsASavedVerdictWithTheKeyboardShortcutsButtonAndTheRemoveButton() throws {
        let dialog = try Self.dialog()
        #expect(dialog.range(of: #"var saved(: Bool)? = false"#, options: .regularExpression) != nil, "MagicKeyVerdict.saved is missing")
        let turned = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func turnedOff(", in: dialog)))
        #expect(turned.contains("saved: true") && turned.contains("warning: true"), "the turn-off-failed verdict is not a saved warning: \(turned)")
        #expect(turned.contains("opens: .keyboardShortcuts") && turned.contains("buttons: []"), "\(turned)")
        let allows = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "var allowsRemove", in: dialog)))
        #expect(allows.contains("saved") && allows.contains(".verdict"), "allowsRemove does not read the verdict's saved: \(allows)")
        #expect(dialog.components(separatedBy: "saved: true").count - 1 == 1, "more than one verdict is saved")
    }

    @Test func theOpeningsAreKeyboardShortcutsAndAccessibility() throws {
        let dialog = try Self.dialog()
        let opening = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "enum MagicKeyOpening", in: dialog)))
        let lines = MagicKeyRoundEightWiringAcceptanceTests.occurrences(of: #"(?m)^\s+case [a-z]\w*(\s*,\s*[a-z]\w*)*\s*$"#, in: opening)
        let cases = lines.flatMap { line in
            line.replacingOccurrences(of: "case ", with: "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        #expect(cases.sorted() == ["accessibility", "keyboardShortcuts"], "\(cases)")
        for gone in ["raycast", "alfred", "func open(", "MagicKeyPopoverText.open("] {
            #expect(!opening.contains(gone), "MagicKeyOpening still has \(gone)")
        }
    }

    @Test func useAnywayAsksForTheTurnOffWithTheIdsAndNamesOfTheFlow() throws {
        let dialog = try Self.dialog()
        let body = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func useAnyway(", in: dialog)))
        #expect(body.contains("MagicKeyFlow.useAnyway(") && body.contains("MagicKeyConfirmation("), "\(body)")
        #expect(!body.contains("switch") && !body.contains("saveOnly"), "\(body)")
        #expect(dialog.contains("func saveChord(_ chord: KeyShortcut)"), "saveChord still takes evidence")
    }

    @Test func theTakenAndTurnOffFailedLinesAreFittedToThePopoverLine() throws {
        let dialog = try Self.dialog()
        for (call, width) in [("MagicKeyText.takenReason(", "MagicKeyLayout.popoverLineWidth"), ("MagicKeyText.turnOffFailed(", "MagicKeyLayout.popoverWarningLineWidth")] {
            let near = try MagicKeyPopoverWiringAcceptanceTests.window(dialog, around: call, before: 350, after: 350)
            #expect(near.contains("ChordInlineText.fitting("), "\(call) is not fitted: \(near)")
            #expect(near.contains(width) && near.contains("MagicKeyLayout.problemFontSize"), "\(call) is not fitted to \(width): \(near)")
        }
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
        var checked = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "func checked(", in: dialog)))
        if checked.contains(".taken(") {
            checked += String(try #require(MagicChordWiringAcceptanceTests.braced(after: "static func taken(", in: dialog)))
        }
        #expect(checked.contains("MagicKeyText.takenReason("), "checked does not use MagicKeyText.takenReason: \(checked)")
        #expect(!checked.contains("takers.map"), "checked still builds a reason per taker")
        #expect(!checked.contains("modifier"), "checked still passes a modifier")
        #expect(!checked.contains(".reason("), "checked still asks each taker for its reason")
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
        "popover-taken-long-name", "card-chord-taken-long-name", "card-none-taken-long-name",
        "popover-recording-chord-empty", "popover-taken-longer-name", "card-chord-taken-longer-name", "card-none-taken-longer-name",
        "card-chord-taken-input-source",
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

    @Test func everyDialogOfTheRenderToolHasItsFixedTakersAndNoShotHasAHint() throws {
        let images = try InputMenuWritesTests.source("MagicKeyImages.swift")
        #expect(images.contains("struct FixedChordTakers: MagicChordTakers"), "no FixedChordTakers")
        #expect(images.contains("chordTakers:"), "the dialogs are not built with chordTakers:")
        #expect(images.contains("MagicChord.isRecommended("), "FixedChordTakers does not answer for ⌥␣ only")
        #expect(!images.contains("suggesting:"), "a shot still builds a hint")
        #expect(!images.contains("modifier:"), "a shot still passes a modifier")
        #expect(images.contains("MagicKeyText.nothingArrived("), "the nothing-arrived shot does not use the core text")
        #expect(images.contains("Microsoft Outlook (Work Profile)") && images.contains("com.microsoft.Outlook"), "the long-name app is missing")
    }

    @Test func theRenderToolSetsTheTakersOfOptionSpaceAndTakesTheButtonsFromTheFlow() throws {
        let images = try InputMenuWritesTests.source("MagicKeyImages.swift")
        #expect(images.contains("MagicKeyFlow.buttons(for:"), "the verdict buttons are not taken from MagicKeyFlow.buttons(for:")
        #expect(images.contains("recommendedTakers"), "the shots do not set the dialog's recommendedTakers")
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
