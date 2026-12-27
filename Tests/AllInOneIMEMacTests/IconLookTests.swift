import AllInOneIMECore
import Testing
@testable import AllInOneIMEMac

struct IconLookTests {
    private static let colors = (IconToken.Color.names + ["#000000", "#FFFFFF", "#FFEB3B", "#0A84FF"]).compactMap { IconToken.Color.named($0) }

    @Test(arguments: [true, false], [true, false]) func everyIconReadsOnItsTileInThePanel(dark: Bool, chosen: Bool) {
        for (strong, color) in [true, false].flatMap({ strong in Self.colors.map { (strong, $0) } }) {
            let backgrounds = chosen ? [PanelLight.chosenFill(dark: dark, strong: strong)] : PanelGround.behindText(dark: dark, seesThrough: true)
            let look = IconLook.inPanel(color, dark: dark, chosen: chosen, seesThrough: true, strong: strong)
            for tile in PanelGround.layer(look.ground.color, look.ground.alpha, over: backgrounds) {
                #expect(MagicKeyPalette.contrast(look.ink, tile) >= 3, "\(color) dark \(dark) chosen \(chosen) strong \(strong)")
            }
        }
    }

    @Test(arguments: [true, false]) func everyIconHasTheSameTileAndItsOwnColor(dark: Bool) {
        let looks = IconToken.Color.names.compactMap { IconToken.Color.named($0) }
            .map { IconLook.inPanel($0, dark: dark, chosen: false, seesThrough: true, strong: false) }
        #expect(looks.allSatisfy { $0.ground == looks.first?.ground && $0.edge == looks.first?.edge })
        #expect(looks.indices.allSatisfy { index in !looks[..<index].contains { $0.ink == looks[index].ink } })
    }

    @Test func theChosenRowsIconIsDarkOnItsLightBlock() {
        for color in Self.colors {
            let look = IconLook.inPanel(color, dark: true, chosen: true, seesThrough: true, strong: false)
            #expect(MagicKeyPalette.contrast(look.ink, PanelGround.gray(1)) >= 3, "\(color)")
        }
    }

    @Test(arguments: [("terminal.fill", "terminal"), ("translate", "translate"), ("nothing.like.this.fill", "nothing.like.this.fill")])
    func aSymbolIsDrawnInLinesWhenItHasThem(name: String, line: String) { #expect(IconLook.lineSymbol(name) == line) }
}
