import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

struct MagicKeyFlowAcceptanceTests {
    static let raycast = MagicChordTaker(kind: .app(bundleID: "com.raycast.macos"), name: "Raycast")
    static let alfred = MagicChordTaker(kind: .app(bundleID: "com.runningwithcrayons.Alfred"), name: "Alfred")
    static let spotlight = MagicChordTaker(kind: .systemHotkey(ids: [64]), name: "Spotlight")
    static let inputSources = MagicChordTaker(kind: .systemHotkey(ids: [60, 61]), name: "Select the previous input source")
    static let system = MagicChordTaker(kind: .system, name: "")
    static let unknown = MagicChordTaker(kind: .unknownApp, name: "")

    @Test func aFreeCombinationHasNoButtons() {
        #expect(MagicKeyFlow.buttons(for: .free).isEmpty)
    }

    @Test(arguments: [MagicChordProblem.notAKey, .escape, .noModifier, .twoModifiers, .editingKey, .shiftTypes, .pasteAnywhere,
                      .panelKey, .menuShortcut, .optionTypes, .switchesApps, .actionKey])
    func aRefusedCombinationOffersOnlyPickAnother(_ problem: MagicChordProblem) {
        #expect(MagicKeyFlow.buttons(for: .refused(problem)) == [.tryAnother], "\(problem)")
    }

    @Test func anAppsCombinationOffersPickAnotherAndUseAnyway() {
        #expect(MagicKeyFlow.buttons(for: .taken([Self.raycast])) == [.tryAnother, .useAnyway])
        #expect(MagicKeyFlow.buttons(for: .taken([Self.alfred])) == [.tryAnother, .useAnyway])
        #expect(MagicKeyFlow.buttons(for: .taken([Self.raycast, Self.alfred])) == [.tryAnother, .useAnyway])
        #expect(MagicKeyFlow.buttons(for: .taken([Self.unknown])) == [.tryAnother, .useAnyway])
    }

    @Test func aMacOSShortcutYouCanTurnOffOffersPickAnotherAndUseAnyway() {
        #expect(MagicKeyFlow.buttons(for: .taken([Self.spotlight])) == [.tryAnother, .useAnyway])
        #expect(MagicKeyFlow.buttons(for: .taken([Self.spotlight, Self.inputSources])) == [.tryAnother, .useAnyway])
    }

    @Test func whatMacOSReservesAndAnEmptyListOfferOnlyPickAnother() {
        #expect(MagicKeyFlow.buttons(for: .taken([Self.system])) == [.tryAnother])
        #expect(MagicKeyFlow.buttons(for: .taken([])) == [.tryAnother])
    }

    @Test func aMixWithoutAReservedCombinationOffersUseAnywayAndOneWithItDoesNot() {
        #expect(MagicKeyFlow.buttons(for: .taken([Self.spotlight, Self.raycast])) == [.tryAnother, .useAnyway])
        #expect(MagicKeyFlow.buttons(for: .taken([Self.raycast, Self.spotlight])) == [.tryAnother, .useAnyway])
        #expect(MagicKeyFlow.buttons(for: .taken([Self.spotlight, Self.unknown])) == [.tryAnother, .useAnyway])
        #expect(MagicKeyFlow.buttons(for: .taken([Self.spotlight, Self.system])) == [.tryAnother])
        #expect(MagicKeyFlow.buttons(for: .taken([Self.raycast, Self.system])) == [.tryAnother])
    }

    @Test func useAnywayAnswersTheIdsAndNamesOfTheSystemHotkeysToTurnOff() {
        let one = MagicKeyFlow.useAnyway([Self.spotlight])
        #expect(one.ids == [64] && one.names == ["Spotlight"], "\(one)")
        let two = MagicKeyFlow.useAnyway([Self.spotlight, Self.inputSources])
        #expect(two.ids == [64, 60, 61] && two.names == ["Spotlight", "Select the previous input source"], "\(two)")
        let none = MagicKeyFlow.useAnyway([Self.raycast])
        #expect(none.ids.isEmpty && none.names.isEmpty, "\(none)")
    }
}
