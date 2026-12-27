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
            #expect(MagicKeyPalette.contrast(PanelLight.chosenQuiet(dark: dark, strong: strong), row) >= 4.5)
            #expect(MagicKeyPalette.contrast(ink.onChosenRow(row), row) >= 4.5)
        }
    }

    @Test(arguments: [true, false]) func theWordsBesideTheCaretsLightRead(dark: Bool) {
        let light: PanelLight.Ground = dark ? .dark : .light, reach = PanelLight.Reach.beforeTitle, beam = PanelBeam()
        let scale = PanelBeam.scale(caretHeight: 18), grounds = PanelBlockGround.comesBack.behindText(dark: dark, seesThrough: true)
        for x in stride(from: 17.0, through: 160, by: 4) {
            let along = x / (scale * reach.length)
            let brightness = beam.brightness(x: along, y: 0) * light.share(at: along) * reach.strength * PanelLight.shareUnderTitle
            for ground in PanelGround.layer(light.tint(at: along), brightness, over: grounds) {
                #expect(MagicKeyPalette.contrast(PanelBlockGround.heading(dark: dark), ground) >= 4.5, "\(x) pt after the caret")
            }
        }
    }

    @Test(arguments: [true, false]) func theTwoKindsOfBlockLookDifferent(dark: Bool) {
        let plain = PanelBlockGround.plain.behindText(dark: dark, seesThrough: true)
        let comesBack = PanelBlockGround.comesBack.behindText(dark: dark, seesThrough: true)
        for (one, other) in zip(plain, comesBack) { #expect(other.blue - other.red > one.blue - one.red + 0.01) }
    }
}
