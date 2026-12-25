import Testing
@testable import AllInOneIMEMac

struct PanelLightTests {
    @Test(arguments: [true, false]) func theChosenBlockReadsAndStandsOut(dark: Bool) {
        let fill = PanelLight.chosenFill(dark: dark), strong = PanelLight.chosenFill(dark: dark, strong: true), panel = PanelGround.solid(dark: dark)
        #expect(MagicKeyPalette.contrast(fill, panel) >= 1.6)
        #expect(MagicKeyPalette.contrast(strong, panel) > MagicKeyPalette.contrast(fill, panel))
        #expect(MagicKeyPalette.contrast(PanelLight.chosenInk, strong) >= 7 && MagicKeyPalette.contrast(PanelLight.chosenInk, fill) >= 7)
        #expect(MagicKeyPalette.contrast(PanelLight.chosenQuiet(dark: dark), fill) >= PanelGround.chosenContrast)
        #expect(MagicKeyPalette.contrast(PanelGround.gray(1), PanelLight.chosenKeycap) >= 4.5)
    }

    @Test(arguments: [true, false]) func theCaretStandsOutOnThePanel(dark: Bool) {
        for ground in PanelGround.behindText(dark: dark, seesThrough: true) {
            #expect(MagicKeyPalette.contrast(PanelLight.caret(dark: dark), ground) >= 3)
        }
    }

    @Test func theLightIsBrightestAtTheCaretAndGoneAtItsEnd() {
        let beam = PanelBeam()
        #expect(beam.brightness(x: 1, y: 0) > 0.6)
        #expect(beam.brightness(x: 1, y: 0) > beam.brightness(x: 60, y: 0) && beam.brightness(x: 60, y: 0) > beam.brightness(x: 200, y: 0))
        #expect(beam.brightness(x: PanelBeam.length, y: 0) == 0)
        #expect(beam.brightness(x: -PanelBeam.lead, y: 0) < 0.01)
        #expect(beam.brightness(x: 60, y: PanelBeam.height / 2) < 0.02)
    }

    @Test func theLightIsShortWhilePickingWordsAndFaintOverText() {
        let picking = PanelLight.reach(waiting: false, picking: true, textAfterCaret: false)
        let typing = PanelLight.reach(waiting: false, picking: false, textAfterCaret: false)
        let waiting = PanelLight.reach(waiting: true, picking: false, textAfterCaret: false)
        #expect(picking.length < typing.length && typing.length < waiting.length)
        #expect(PanelLight.reach(waiting: true, picking: true, textAfterCaret: true).strength < picking.strength)
    }

    @Test(arguments: [true, false]) func thePicturesAreMadeForBothAppearances(dark: Bool) throws {
        let made = try #require(PanelLightPictures.make(dark: dark))
        #expect(made.specks.count == 2 && made.beam.height == Int(PanelBeam.height * PanelLightPictures.pixels))
    }
}
