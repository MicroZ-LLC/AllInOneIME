import Foundation
import Testing

struct MagicKeyDialogStateWiringAcceptanceTests {
    static func source(_ name: String) throws -> String { try InputMenuWritesTests.source(name) }

    static func body(_ marker: String, in file: String) throws -> String {
        String(try #require(MagicChordWiringAcceptanceTests.braced(after: marker, in: try source(file)), "no \(marker) in \(file)"))
    }

    static func find(_ pattern: String, in text: String) -> Range<String.Index>? {
        text.range(of: pattern, options: .regularExpression)
    }

    static func staleCheck(in turned: String) throws -> Range<String.Index> {
        try #require(find(#"guard\s+(self\.)?stage\s*==\s*(Stage)?\.checking\(chord\)\s*else|if\s+(self\.)?stage\s*!=\s*(Stage)?\.checking\(chord\)"#, in: turned),
                     "turnedOff never checks that the stage is still .checking(chord): \(turned)")
    }

    static func innermostBlock(around index: String.Index, in text: String) -> Substring {
        var depth = 0
        var start = index
        while start > text.startIndex {
            start = text.index(before: start)
            if text[start] == "}" { depth += 1 }
            if text[start] == "{" {
                if depth == 0 { break }
                depth -= 1
            }
        }
        var end = index
        depth = 0
        while end < text.endIndex {
            if text[end] == "{" { depth += 1 }
            if text[end] == "}" {
                if depth == 0 { break }
                depth -= 1
            }
            end = text.index(after: end)
        }
        return text[start..<end]
    }

    @Test func turnOffShowsCheckingBeforeItQueuesTheWork() throws {
        let turnOff = try Self.body("func turnOff(", in: "MagicKeyDialog.swift")
        let checking = try #require(Self.find(#"stage\s*=\s*(Stage)?\.checking\((confirmation\.)?chord\)"#, in: turnOff),
                                    "turnOff never sets the stage to .checking of the confirmed chord: \(turnOff)")
        let queued = try #require(turnOff.range(of: "MagicChordStatus.queue.async"), "turnOff does not queue on MagicChordStatus.queue")
        #expect(checking.lowerBound < queued.lowerBound, "the stage is set to .checking only after the work is queued")
    }

    @Test func aSupersededTakeoverSavesNothing() throws {
        let turned = try Self.body("func turnedOff(", in: "MagicKeyDialog.swift")
        let check = try Self.staleCheck(in: turned)
        let save = try #require(turned.range(of: "saveChord(chord)"), "turnedOff never saves the chord")
        #expect(check.lowerBound < save.lowerBound, "the stage check comes after saveChord(chord)")
        let early = turned[..<check.lowerBound]
        #expect(!early.contains("save") && !early.contains("finished") && !early.contains("stage ="), "turnedOff acts before the stage check: \(early)")
        let block = try #require(MagicChordWiringAcceptanceTests.braced(after: String(turned[check]), in: String(turned[check.lowerBound...])))
        #expect(block.contains("return"), "a superseded takeover does not return: \(block)")
        #expect(!block.contains("saveChord") && !block.contains("settings.save()") && !block.contains("magicChord ="),
                "a superseded takeover still saves: \(block)")
    }

    @Test func aSupersededTakeoverRechecksSoUnneededShortcutsComeBackOn() throws {
        let turned = try Self.body("func turnedOff(", in: "MagicKeyDialog.swift")
        let check = try Self.staleCheck(in: turned)
        let block = try #require(MagicChordWiringAcceptanceTests.braced(after: String(turned[check]), in: String(turned[check.lowerBound...])))
        let recheck = try #require(block.range(of: "MagicChordStatus.shared.recheck(model: settings)"),
                                   "a superseded takeover does not recheck, so the macOS shortcuts stay off: \(block)")
        let leave = try #require(block.range(of: "return"), "a superseded takeover does not return: \(block)")
        #expect(recheck.lowerBound < leave.lowerBound, "the recheck comes after return")
    }

    @Test func aSuccessfulTakeoverLeavesTheStageIdleAndFinishes() throws {
        let turned = try Self.body("func turnedOff(", in: "MagicKeyDialog.swift")
        let finished = try #require(turned.range(of: "finished = true"), "a successful takeover never sets finished to true: \(turned)")
        let success = Self.innermostBlock(around: finished.lowerBound, in: turned)
        #expect(Self.find(#"stage\s*=\s*(Stage)?\.idle"#, in: String(success)) != nil,
                "a successful takeover leaves the stage at .checking, not .idle: \(success)")
    }

    @Test func stopListeningDiscardsAnUnsavedVerdict() throws {
        let stop = try Self.body("func stopListening()", in: "MagicKeyDialog.swift")
        #expect(stop.contains(".verdict"), "stopListening keeps a discarded verdict: \(stop)")
        #expect(Self.find(#"!\s*\w+\.saved|\.saved\s*==\s*false|saved:\s*false"#, in: stop) != nil,
                "stopListening does not single out an unsaved verdict: \(stop)")
        #expect(Self.find(#"stage\s*=\s*(Stage)?\.idle"#, in: stop) != nil, "stopListening never sets the stage to .idle: \(stop)")
    }

    @Test func stopListeningKeepsASavedVerdict() throws {
        let stop = try Self.body("func stopListening()", in: "MagicKeyDialog.swift")
        #expect(stop.contains(".saved"), "stopListening does not tell a saved verdict from an unsaved one: \(stop)")
        #expect(Self.find(#"case[^\n:]*\.verdict\s*:"#, in: stop) == nil, "every verdict is treated the same, saved or not: \(stop)")
    }

    @Test func stopListeningKeepsTheVerdictWhileAConfirmationIsAsked() throws {
        let stop = try Self.body("func stopListening()", in: "MagicKeyDialog.swift")
        #expect(Self.find(#"confirming\s*==\s*nil"#, in: stop) != nil,
                "stopListening discards the verdict even while a confirmation is asked: \(stop)")
    }

    @Test func dismissingTheConfirmationClearsItAndStopsListeningWhenThePopoverIsClosed() throws {
        let card = try Self.source("MagicKeyCard.swift")
        let binding = try #require(Self.find(#"Binding\(\s*get:\s*\{\s*dialog\.confirming"#, in: card), "no isPresented binding over dialog.confirming")
        let set = String(try #require(MagicChordWiringAcceptanceTests.braced(after: "set:", in: String(card[binding.lowerBound...])), "the binding has no setter"))
        #expect(set.contains("dialog.confirming = nil"), "dismissing does not clear dialog.confirming: \(set)")
        #expect(Self.find(#"(!\s*(self\.)?open\b|\bopen\s*==\s*false)[^}]*dialog\.stopListening\(\)"#, in: set) != nil,
                "dismissing with the popover closed does not call dialog.stopListening(): \(set)")
    }

    @Test func aFreeCombinationIsSavedAndLeavesTheStageIdle() throws {
        let checked = try Self.body("func checked(", in: "MagicKeyDialog.swift")
        let save = try #require(checked.range(of: "saveChord(chord)"), "checked never saves a free combination: \(checked)")
        let finished = try #require(Self.find(#"finished\s*=\s*true"#, in: checked), "checked never sets finished to true: \(checked)")
        #expect(save.lowerBound < finished.lowerBound, "checked finishes before it saves the chord")
        let free = Self.innermostBlock(around: finished.lowerBound, in: checked)
        #expect(Self.find(#"stage\s*=\s*(Stage)?\.idle"#, in: String(free)) != nil,
                "a free combination leaves the stage at .checking, so it cannot be removed after reopening: \(free)")
    }

    @Test func noFunctionFinishesWhileTheStageCanStillBeChecking() throws {
        let dialog = try Self.source("MagicKeyDialog.swift")
        let idle = #"stage\s*=\s*(Stage)?\.idle"#
        let helper = MagicChordWiringAcceptanceTests.braced(after: "func stopRecorders()", in: dialog).map(String.init) ?? ""
        let helperClearsChecking = helper.contains(".checking") && Self.find(idle, in: helper) != nil
        var from = dialog.startIndex
        var sites = 0
        while let finished = dialog.range(of: #"finished\s*=\s*true"#, options: .regularExpression, range: from..<dialog.endIndex) {
            from = finished.upperBound
            sites += 1
            let start = try #require(dialog.range(of: "func ", options: .backwards, range: dialog.startIndex..<finished.lowerBound))
            let name = String(dialog[start.upperBound...].prefix { $0 != "(" })
            let block = String(Self.innermostBlock(around: finished.lowerBound, in: dialog))
            let before = String(dialog[start.lowerBound..<finished.lowerBound])
            let cleared = Self.find(idle, in: block) != nil || (helperClearsChecking && before.contains("stopRecorders()"))
            #expect(cleared, "\(name) sets finished to true and can leave the stage at .checking")
        }
        #expect(sites > 0, "nothing sets finished to true")
    }
}
