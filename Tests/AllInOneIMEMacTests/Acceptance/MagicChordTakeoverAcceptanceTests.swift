import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

struct MagicChordTakeoverAcceptanceTests {
    typealias Flow = MagicKeyFlowAcceptanceTests
    typealias Recheck = MagicChordRecheckAcceptanceTests

    static let appOnly: [[MagicChordTaker]] = [[Flow.raycast], [Flow.unknown], [Flow.raycast, Flow.alfred]]

    static let takeable: [[MagicChordTaker]] = [
        [Flow.raycast], [Flow.unknown], [Flow.spotlight], [Flow.raycast, Flow.alfred], [Flow.spotlight, Flow.raycast], [Flow.unknown, Flow.spotlight],
    ]

    static let notTakeable: [[MagicChordTaker]] = [
        [], [Flow.system], [Flow.system, Flow.raycast], [Flow.raycast, Flow.system], [Flow.spotlight, Flow.system],
    ]

    @Test(arguments: MagicChordTakeoverAcceptanceTests.takeable)
    func useAnywayIsOfferedForAnyTakersWithoutAReservedOne(_ takers: [MagicChordTaker]) {
        #expect(MagicKeyFlow.buttons(for: .taken(takers)) == [.tryAnother, .useAnyway], "\(takers)")
    }

    @Test(arguments: MagicChordTakeoverAcceptanceTests.notTakeable)
    func aReservedCombinationOrNoTakerOffersOnlyPickAnother(_ takers: [MagicChordTaker]) {
        #expect(MagicKeyFlow.buttons(for: .taken(takers)) == [.tryAnother], "\(takers)")
    }

    @Test(arguments: MagicChordTakeoverAcceptanceTests.appOnly)
    func useAnywayHasNothingToTurnOffForApps(_ takers: [MagicChordTaker]) {
        let found = MagicKeyFlow.useAnyway(takers)
        #expect(found.ids.isEmpty && found.names.isEmpty, "\(found)")
    }

    @Test func useAnywayTurnsOffOnlyTheMacOSShortcutOfAMix() {
        let found = MagicKeyFlow.useAnyway([Flow.raycast, Flow.spotlight, Flow.unknown])
        #expect(found.ids == [64] && found.names == ["Spotlight"], "\(found)")
    }

    @Test(arguments: MagicChordTakeoverAcceptanceTests.appOnly)
    func theRecheckFindsNoProblemWhenOnlyAppsUseTheChord(_ takers: [MagicChordTaker]) throws {
        let rig = try Recheck.rig(takers: takers)
        #expect(rig.recheck.run(Recheck.config(Recheck.commandSpace)) == .free)
        #expect(rig.store.records.count == 1, "the macOS shortcut turned off for the chord stays off")
    }

    @Test func theRecheckReportsOnlyTheMacOSTakersOfAMix() throws {
        for (takers, left) in [([Flow.spotlight, Flow.raycast], Flow.spotlight), ([Flow.raycast, Flow.spotlight], Flow.spotlight),
                               ([Flow.system, Flow.raycast], Flow.system), ([Flow.unknown, Flow.system], Flow.system)] {
            let rig = try Recheck.rig(takers: takers)
            #expect(rig.recheck.run(Recheck.config(Recheck.commandSpace)) == .taken([left]), "\(takers)")
        }
    }

    static let popoverLines: [(name: String, english: String, chinese: String)] = [
        ("appKeepsElsewhere", "In text fields it opens AllInOneIME; elsewhere, the other app.",
         "在文本框里它打开 AllInOneIME，在别处仍打开那个 App。"),
        ("needsAccessibility", "Without Accessibility, it opens the other app in text fields too.",
         "没有「辅助功能」权限，在文本框里它也打开那个 App。"),
    ]

    @Test func thePopoversNewLinesAreNamedAsTheSpecSays() throws {
        let source = try MagicChordWiringAcceptanceTests.source("../AllInOneIMEMac/MagicKeyPopoverText.swift")
        for line in Self.popoverLines {
            let body = try #require(MagicChordWiringAcceptanceTests.braced(after: "static var \(line.name): String", in: source),
                                    "no MagicKeyPopoverText.\(line.name)")
            #expect(body.contains("tr(\"\(line.chinese)\", \"\(line.english)\")"), "\(body)")
        }
    }

    @MainActor
    @Test(arguments: MagicKeyOneLineAcceptanceTests.languages)
    func thePopoversNewLinesAreInTheCatalogAndFitOneLine(_ language: String) throws {
        for line in Self.popoverLines {
            let text = try MagicKeyRoundSevenCatalog.text(line.english, in: language)
            if language == "zh-Hans" { #expect(text == line.chinese, "\(text)") }
            let width = MagicKeyOneLineAcceptanceTests.width(text, fontSize: MagicKeyLayout.problemFontSize)
            #expect(width <= MagicKeyLayout.popoverLineWidth, "\(language): \(width) pt wide: \(text)")
        }
    }
}

struct MagicChordTakeoverWiringAcceptanceTests {
    typealias Wiring = MagicChordWiringAcceptanceTests

    static func body(after marker: String, in file: String) throws -> String {
        String(try #require(Wiring.braced(after: marker, in: try Wiring.source(file)), "no \(marker) in \(file)"))
    }

    @Test func useAnywaySavesAnAppsChordAtOnceAndAsksOnlyForMacOSShortcuts() throws {
        let body = try Self.body(after: "func useAnyway(", in: "MagicKeyDialog.swift")
        for part in ["MagicKeyFlow.useAnyway(", "isEmpty", "saveChord(chord)", "stage = .idle", "finished = true", "MagicKeyConfirmation("] {
            #expect(body.contains(part), "useAnyway() lacks \(part): \(body)")
        }
    }

    @Test func theVerdictHasASecondLineThePopoverShows() throws {
        let dialog = try Wiring.source("MagicKeyDialog.swift")
        let verdict = try Self.body(after: "struct MagicKeyVerdict", in: "MagicKeyDialog.swift")
        #expect(verdict.contains("var detail: String?"), "\(verdict)")
        for part in ["MagicKeyPopoverText.appKeepsElsewhere", "MagicKeyPopoverText.needsAccessibility", "AXIsProcessTrusted", "isApp", "detail:"] {
            #expect(dialog.contains(part), "MagicKeyDialog.swift lacks \(part)")
        }
        let popover = try Wiring.source("MagicKeyPopover.swift")
        #expect(popover.contains(".detail"), "the popover doesn't show the second line")
    }

    static func promptFunctions() throws -> [String] {
        let folder = StringCatalogTests.root.appendingPathComponent("Sources/AllInOneIME")
        let pattern = try Regex("func (\\w+)\\(")
        var names: [String] = []
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in source.matches(of: pattern) {
                guard let name = match.output[1].substring,
                      let body = Wiring.braced(after: String(source[match.range]), in: source),
                      body.contains("AXIsProcessTrustedWithOptions"),
                      body.contains("settingsURL") || body.contains("Privacy_Accessibility") else { continue }
                names.append(String(name))
            }
        }
        return names
    }

    static func calls(_ name: String, in text: String) -> Bool {
        text.components(separatedBy: "\(name)(").count > text.components(separatedBy: "func \(name)(").count
    }

    @Test func theAccessibilityOpeningSharesTheStartPagesPermissionAction() throws {
        let opening = try Self.body(after: "enum MagicKeyOpening", in: "MagicKeyDialog.swift")
        #expect(opening.contains("accessibility"), "\(opening)")
        let dialog = try Wiring.source("MagicKeyDialog.swift")
        #expect(dialog.contains(".accessibility"), "no verdict offers the Accessibility button")
        #expect(!dialog.contains("AXIsProcessTrustedWithOptions") && !dialog.contains("Privacy_Accessibility"), "the action is copied")
        let card = try Wiring.source("StartPermissionsCard.swift")
        let names = try Self.promptFunctions()
        #expect(names.contains { Self.calls($0, in: opening) && Self.calls($0, in: card) },
                "the opening and the permission card don't call one function that prompts and opens the pane: \(names)")
    }

    @Test func theTurnOffTakesAMissingShortcutsParametersFromTheDefaultsOnly() throws {
        let body = try Self.body(after: "func turnOff(_ confirmation", in: "MagicKeyDialog.swift")
        #expect(body.contains("SymbolicHotkeys.defaultParameters"), "\(body)")
        #expect(!body.contains("allHotkeys") && !body.contains("SymbolicHotkeys.parameters("), "a snapshot of the preferences is used: \(body)")
    }

    @Test func theLaunchCheckLoadsTheConfigOffTheMainThread() throws {
        let main = try Wiring.source("main.swift")
        #expect(main.contains("MagicChordStatus.shared.recheckAtStart()"), "main.swift doesn't call recheckAtStart()")
        #expect(!main.contains("MagicChordStatus.shared.recheck(config:"), "main.swift still reads the config itself")
        let body = try Self.body(after: "func recheckAtStart(", in: "MagicChordStatus.swift")
        #expect(!body.contains("LiveConfig"), "\(body)")
        let status = try Wiring.source("MagicChordStatus.swift")
        let loadsThere = Self.queued(body)?.contains("Config.load") == true && !Self.beforeQueue(body).contains("Config.load")
        let passesLoader = try Self.passesLoaderToTheQueue(body, in: status)
        #expect(loadsThere || passesLoader, "the config isn't loaded on MagicChordStatus.queue only: \(body)")
    }

    static func queued(_ body: String) -> Substring? { Wiring.braced(after: "queue.async", in: body) }

    static func beforeQueue(_ body: String) -> Substring { body[..<(body.range(of: "queue.async")?.lowerBound ?? body.endIndex)] }

    static func passesLoaderToTheQueue(_ body: String, in status: String) throws -> Bool {
        let call = try Regex("(\\w+)\\s*[({]")
        let parameter = try Regex("(\\w+):\\s*(?:@\\w+\\s+)*\\(\\)\\s*(?:throws\\s*)?->\\s*Config")
        return body.matches(of: call).contains { match in
            guard let name = match.output[1].substring, let closure = Wiring.braced(after: String(name), in: body),
                  closure.contains("Config.load"), !body.replacingOccurrences(of: closure, with: "").contains("Config.load") else { return false }
            return status.ranges(of: "func \(name)(").contains { declaration in
                let rest = String(status[declaration.lowerBound...])
                guard let helper = Wiring.braced(after: "func \(name)(", in: rest).map(String.init),
                      let loader = rest.prefix(while: { $0 != "{" }).firstMatch(of: parameter)?.output[1].substring else { return false }
                return queued(helper)?.contains("\(loader)()") == true && !beforeQueue(helper).contains("\(loader)()")
            }
        }
    }
}
