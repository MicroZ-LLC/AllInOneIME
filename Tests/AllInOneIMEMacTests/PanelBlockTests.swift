import Testing
@testable import AllInOneIMEMac

struct PanelBlockTests {
    @Test(arguments: [true, false]) func theTitleOfTheBlockThatComesBackReads(dark: Bool) {
        for ground in PanelBlockGround.comesBack.behindText(dark: dark, seesThrough: true) {
            #expect(MagicKeyPalette.contrast(PanelBlockGround.heading(dark: dark), ground) >= 4.5)
        }
    }

    @Test(arguments: PanelBlockInk.allCases, [true, false]) func aTasksStateReadsOnEveryBlockAndOnTheRowPointedAt(ink: PanelBlockInk, dark: Bool) {
        for ground in PanelBlockGround.allCases.flatMap({ $0.behindText(dark: dark, seesThrough: true) }) {
            #expect(MagicKeyPalette.contrast(ink.onBlocks(dark: dark), ground) >= 4.5)
        }
        for strong in [true, false] {
            let row = PanelLight.chosenFill(dark: dark, strong: strong)
            #expect(MagicKeyPalette.contrast(ink.onChosenRow(row), row) >= 4.5)
        }
    }

    @Test(arguments: [true, false]) func theTwoKindsOfBlockLookDifferent(dark: Bool) {
        let plain = PanelBlockGround.plain.behindText(dark: dark, seesThrough: true)
        let comesBack = PanelBlockGround.comesBack.behindText(dark: dark, seesThrough: true)
        for (one, other) in zip(plain, comesBack) { #expect(other.blue - other.red > one.blue - one.red + 0.01) }
    }
}
