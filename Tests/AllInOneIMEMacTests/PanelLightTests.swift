import AppKit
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
            #expect(MagicKeyPalette.contrast(PanelLight.hearingCaret(dark: dark), ground) >= 3)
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
        let picking = PanelLight.reach(waiting: false, picking: true, after: .nothing)
        let typing = PanelLight.reach(waiting: false, picking: false, after: .nothing)
        let waiting = PanelLight.reach(waiting: true, picking: false, after: .nothing)
        #expect(picking.length < typing.length && typing.length < waiting.length)
        #expect(PanelLight.reach(waiting: true, picking: true, after: .text).strength < picking.strength)
    }

    @Test(arguments: [true, false]) func theHintAfterTheCaretStaysReadableUnderTheLight(dark: Bool) throws {
        let ground: PanelLight.Ground = dark ? .dark : .light, reach = PanelLight.reach(waiting: false, picking: false, after: .hint)
        let fields = PanelGround.layer(PanelGround.gray(dark ? 1 : 0), dark ? 0.06 : 0.035, over: PanelGround.behindText(dark: dark, seesThrough: true))
        let field = try #require(fields.first)
        let ink = MagicKeyPalette.legible(field, on: fields, minimum: PanelGround.textContrast, dark: dark), beam = PanelBeam()
        for x in stride(from: 4.0, through: 120, by: 4) {
            let along = x / (22 / PanelBeam.caretHeight * 1.3 * reach.length)
            let lit = PanelGround.layer(ground.near, beam.brightness(x: along, y: 0) * ground.share(at: along) * reach.strength, over: [ink, field])
            #expect(MagicKeyPalette.contrast(lit[0], lit[1]) >= 4.5, "\(x) pt after the caret")
        }
    }

    @Test(arguments: [PanelLight.Ground.dark, .light, .darkPage, .lightPage, .darkHearing, .lightHearing]) func thePicturesAreMadeForEveryGround(ground: PanelLight.Ground) throws {
        let made = try #require(PanelLightPictures.make(on: ground))
        #expect(made.specks.count == 2 && made.beam.height == Int(PanelBeam.height * PanelLightPictures.pixels))
    }

    @Test(arguments: [("FFFFFF", 3), ("1E1E1E", 4.5), ("000000", 4.5)]) func aSuggestionReadsOnEveryPage(page: String, least: Double) throws {
        let ground = MagicKeyPalette.RGB(hex: try #require(Int(page, radix: 16)))
        #expect(MagicKeyPalette.contrast(PanelLight.suggestion, ground) >= least)
    }

    @Test(arguments: [("FFFFFF", false, 2.3, 1.7), ("FFFFFF", true, 2.3, 1.65), ("1E1E1E", true, 2.7, 2.1), ("000000", true, 3.6, 2.5),
                      ("1E1E1E", false, 1.7, 1.45), ("000000", false, 2.15, 1.7)], [4, 12, 40])
    func aSuggestionComesOutOfItsLight(on page: (hex: String, dark: Bool, first: Double, least: Double), letters: Int) throws {
        let ground = MagicKeyPalette.RGB(hex: try #require(Int(page.hex, radix: 16))), glow = PanelLight.Ground.page(dark: page.dark)
        let height = 17.0, reach = PanelLight.Reach.suggesting, scale = height / PanelBeam.caretHeight * 1.3 * reach.length, beam = PanelBeam()
        func contrast(_ index: Int) throws -> Double {
            let x = (PanelLight.suggestionLead(lineHeight: height) + (Double(index) + 0.5) * height * 0.45) / scale
            let lit = try #require(PanelGround.layer(glow.tint(at: x), beam.brightness(x: x, y: 0) * glow.share(at: x) * reach.strength, over: [ground]).first)
            let ink = try #require(PanelGround.layer(PanelLight.suggestion, PanelLight.suggestionShare(index, of: letters), over: [lit]).first)
            return MagicKeyPalette.contrast(ink, lit)
        }
        #expect(try contrast(0) >= page.first)
        for index in 0..<letters { #expect(try contrast(index) >= page.least, "letter \(index) of \(letters)") }
    }

    @Test(arguments: [("FFFFFF", false), ("1E1E1E", true)]) func theSettledLightOfASuggestionIsSeen(page: String, dark: Bool) throws {
        let ground = MagicKeyPalette.RGB(hex: try #require(Int(page, radix: 16))), glow = PanelLight.Ground.page(dark: dark), beam = PanelBeam()
        for x in [1.0, 24, 60] {
            let share = beam.brightness(x: x, y: 0) * glow.share(at: x) * PanelLight.Reach.suggesting.strength
            let lit = try #require(PanelGround.layer(glow.tint(at: x), share, over: [ground]).first)
            #expect(MagicKeyPalette.contrast(lit, ground) >= 1.3, "\(x) into the light")
        }
    }

    @Test func aSuggestionFadesFromItsFirstLetterToItsLast() {
        let shares = (0..<8).map { PanelLight.suggestionShare($0, of: 8) }
        #expect(shares.first == 1 && shares == shares.sorted(by: >))
        #expect(abs((shares.last ?? 0) - PanelLight.suggestionEnd) < 1e-9)
        #expect(PanelLight.suggestionShare(1, of: 2) > PanelLight.suggestionEnd)
    }

    @MainActor @Test(arguments: [(8.0, 400.0), (200.0, 400.0), (380.0, 400.0), (395.0, 400.0)]) func theLightFadesOutBeforeEitherSideAndIsWholeAtTheCaret(caret: Double, width: Double) {
        let fade = PanelLightView.sideFade(caret: caret, width: width)
        #expect(fade == fade.sorted() && fade[0] * width >= 1 && (1 - fade[3]) * width >= 1, "dark in the last point: \(fade)")
        #expect(fade[1] > 0 && fade[1] * width < caret && fade[2] < 1 && fade[2] * width > caret)
    }

    @MainActor @Test func aChangeOfTheDisplayOptionsReachesTheLight() async throws {
        let view = PanelLightView(frame: .zero)
        var told = 0
        view.displayOptionsChanged = { told += 1 }
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        for _ in 0..<100 where told == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(told == 1)
    }

    @MainActor @Test func aJumpEndsTheGlideBeforeIt() {
        let view = PanelLightView(frame: .zero), area = NSRect(x: 0, y: 0, width: 600, height: 80)
        func move(to x: Double, _ y: Double, _ text: String) {
            view.show(PanelLightView.Place(caret: CGRect(x: x, y: y, width: 2, height: 22), reach: .typing, ground: .dark), in: area, typed: text, moves: true)
        }
        move(to: 500, 10, "a")
        move(to: 510, 10, "ab")
        #expect(view.isGliding)
        move(to: 20, 40, "abc")
        #expect(!view.isGliding)
        view.still()
    }

    @MainActor @Test func aFainterLightEndsThePulseOfTheBrighterOne() {
        let view = PanelLightView(frame: .zero), caret = CGRect(x: 40, y: 10, width: 2, height: 22)
        func show(_ reach: PanelLight.Reach) {
            view.show(PanelLightView.Place(caret: caret, reach: reach, ground: .dark), in: NSRect(x: 0, y: 0, width: 300, height: 42), typed: "", moves: true)
        }
        show(.waiting)
        #expect(view.isFlaring)
        show(.beforeHint)
        #expect(!view.isFlaring)
        view.still()
    }

    @MainActor @Test func theLightStopsWhenToldTo() {
        let view = PanelLightView(frame: .zero), place = PanelLightView.Place(caret: CGRect(x: 40, y: 10, width: 2, height: 22), reach: .typing, ground: .dark)
        view.show(place, in: NSRect(x: 0, y: 0, width: 300, height: 42), typed: "a", moves: true)
        #expect(view.isMoving)
        view.still()
        #expect(!view.isMoving)
    }

    @MainActor @Test(arguments: [24.0, 50, 76]) func theLightComesOutOfTheCaretOnWhicheverLineItIs(middle: Double) {
        let view = PanelLightView(frame: .zero), caret = CGRect(x: 120, y: middle - 11, width: 2, height: 22)
        view.show(PanelLightView.Place(caret: caret, reach: .typing, ground: .dark), in: NSRect(x: 0, y: 0, width: 400, height: 100), typed: "a", moves: false)
        for centre in [view.lampCentre, view.caretCentre] {
            #expect(abs(centre.x - caret.midX) < 0.01 && abs(centre.y - middle) < 0.01, "\(centre)")
        }
    }
}
