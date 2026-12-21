import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyPaletteTests {
    @Test func descriptionActionLabelAndKeycapDigitReachFourPointFiveToOneOnTheSelectedHighlight() throws {
        try DockMagnifyPaletteChild.child.run("contrast")
    }

    @Test func theSameThreeReachFourPointFiveToOneWithIncreaseContrast() throws {
        try DockMagnifyPaletteChild.child.run("increased")
    }

    @Test func theSelectedRowsKeycapIsFilledWithTheSelectedKeycapFillInLightAndDark() throws {
        try DockMagnifyPaletteChild.child.run("keycapPixel")
    }

    @Test func theSelectedRowsDescriptionIsDrawnInTheSelectedCommentInkInLightAndDark() throws {
        try DockMagnifyPaletteChild.child.run("descriptionPixel")
    }

    @Test func anUnselectedRowsKeycapIsNotFilledWithTheSelectedKeycapFill() throws {
        try DockMagnifyPaletteChild.child.run("unselected")
    }
}

private enum DockMagnifyPaletteChild {
    static let child = DockMagnifyChild(name: "palette", scenarios: [
        ("contrast", "Palette.contrast(increased: false)"), ("increased", "Palette.contrast(increased: true)"),
        ("keycapPixel", "Palette.keycapPixel()"), ("descriptionPixel", "Palette.descriptionPixel()"),
        ("unselected", "Palette.unselected()")], body: DockMagnifyChild.pixels + body)

    static let body = #"""
        @MainActor enum Palette {
            static let appearances: [(NSAppearance, String)] = [(NSAppearance(named: .aqua)!, "light"), (NSAppearance(named: .darkAqua)!, "dark")]

            static func contrast(increased: Bool) {
                for (appearance, label) in appearances {
                    appearance.performAsCurrentDrawingAppearance {
                        let palette = CandidateView.palette(appearance: appearance, increaseContrast: increased)
                        let panel = Colors.components(CandidateView.background)
                        let highlight = Colors.mixed(palette.selectedFill, over: Array(panel.prefix(3)))
                        let description = Colors.mixed(palette.selectedComment, over: highlight)
                        let action = Colors.mixed(palette.selectedInk, over: highlight)
                        let keycap = Colors.mixed(palette.selectedKeycapFill, over: highlight)
                        let digit = Colors.mixed(.white, over: keycap)
                        let tag = "\(label) increaseContrast=\(increased)"
                        let seenDescription = Colors.ratio(description, highlight)
                        let seenAction = Colors.ratio(action, highlight)
                        let seenDigit = Colors.ratio(digit, keycap)
                        Check.expect(seenDescription >= 4.5, "\(tag): description over the selected highlight expected at least 4.5:1, saw \(seenDescription)")
                        Check.expect(seenAction >= 4.5, "\(tag): action label over the selected highlight expected at least 4.5:1, saw \(seenAction)")
                        Check.expect(seenDigit >= 4.5, "\(tag): white digit over the selected keycap fill expected at least 4.5:1, saw \(seenDigit)")
                    }
                }
            }

            static func prepared(_ model: PanelModel, _ appearance: NSAppearance, selected: Int) -> CandidateView {
                let view = Rig.rest(Rig.with(model, selected))
                view.appearance = appearance
                view.drawsBackground = true
                view.frame = NSRect(origin: .zero, size: view.contentSize)
                return view
            }

            static func resolved(_ color: NSColor, _ appearance: NSAppearance) -> NSColor {
                var out = color
                appearance.performAsCurrentDrawingAppearance { out = color.usingColorSpace(.deviceRGB) ?? color }
                return out
            }

            static func keycapPixel() {
                let model = Fixtures.commandPanel()
                for (appearance, label) in appearances {
                    let view = prepared(model, appearance, selected: 1)
                    guard let frame = view.rowFrame(1), let cap = view.magnifiedParts(1)?.keycap, let shot = Snapshot(view, view.bounds, factor: 3) else {
                        Check.expect(false, "\(label): no snapshot or no keycap")
                        continue
                    }
                    let palette = CandidateView.palette(appearance: appearance, increaseContrast: CandidateView.increasesContrast)
                    let highlight = shot.pixel(atPoint: NSPoint(x: frame.minX + 4, y: frame.midY))
                    let seen = shot.pixel(atPoint: NSPoint(x: cap.minX + 3, y: cap.midY))
                    let fill = Colors.mixed(resolved(palette.selectedKeycapFill, appearance), over: Colors.unit(highlight))
                    let expected = fill.map { Int(($0 * 255).rounded()) }
                    Check.expect(Colors.close(seen, expected, tolerance: 8),
                                 "\(label): selected keycap fill pixel expected selectedKeycapFill over the highlight \(expected) (within 8), saw \(seen) over highlight \(highlight)")
                }
            }

            static func descriptionPixel() {
                let model = Fixtures.commandPanel()
                for (appearance, label) in appearances {
                    let view = prepared(model, appearance, selected: 1)
                    guard let frame = view.rowFrame(1), let description = view.magnifiedParts(1)?.description,
                          let shot = Snapshot(view, view.bounds, factor: 3) else {
                        Check.expect(false, "\(label): no snapshot or no description")
                        continue
                    }
                    let palette = CandidateView.palette(appearance: appearance, increaseContrast: CandidateView.increasesContrast)
                    let highlight = shot.pixel(atPoint: NSPoint(x: frame.minX + 4, y: frame.midY))
                    var extreme = highlight, distance = 0
                    let s = shot.scale
                    for y in Int(description.minY * s)..<Int(description.maxY * s) {
                        for x in Int(description.minX * s)..<Int(description.maxX * s) {
                            let pixel = (0..<3).map { shot.channel(x, y, $0) }
                            let away = (0..<3).reduce(0) { $0 + abs(pixel[$1] - highlight[$1]) }
                            if away > distance { distance = away; extreme = pixel }
                        }
                    }
                    let ink = Colors.mixed(resolved(palette.selectedComment, appearance), over: Colors.unit(highlight))
                    let expected = ink.map { Int(($0 * 255).rounded()) }
                    let ratio = Colors.ratio(Colors.unit(extreme), Colors.unit(highlight))
                    Check.expect(ratio >= 4.2, "\(label): the most extreme ink pixel of the selected row's description \(extreme) over the highlight \(highlight) expected at least 4.2:1 (selectedComment), saw \(ratio):1")
                    Check.expect(Colors.close(extreme, expected, tolerance: 16),
                                 "\(label): the most extreme description ink pixel expected selectedComment over the highlight \(expected) (within 16), saw \(extreme)")
                }
            }

            static func unselected() {
                let model = Fixtures.commandPanel()
                for (appearance, label) in appearances {
                    let view = prepared(model, appearance, selected: 1)
                    guard let other = view.rowFrame(4), let cap = view.magnifiedParts(4)?.keycap, let shot = Snapshot(view, view.bounds, factor: 3) else {
                        Check.expect(false, "\(label): no snapshot or no keycap")
                        continue
                    }
                    let palette = CandidateView.palette(appearance: appearance, increaseContrast: CandidateView.increasesContrast)
                    let plain = shot.pixel(atPoint: NSPoint(x: other.minX + 4, y: other.midY))
                    let seen = shot.pixel(atPoint: NSPoint(x: cap.minX + 3, y: cap.midY))
                    let accent = Colors.mixed(resolved(palette.selectedKeycapFill, appearance), over: Colors.unit(plain)).map { Int(($0 * 255).rounded()) }
                    Check.expect(!Colors.close(seen, accent, tolerance: 8), "\(label): an unselected row's keycap \(seen) must not use the selected keycap fill \(accent)")
                }
            }
        }

        """#
}
