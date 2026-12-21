import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyContrastTests {
    @Test func theActionLabelReachesFourPointFiveToOneOnTheSelectedHighlightInLightAndDark() throws {
        try DockMagnifyContrastChild.child.run("action")
    }

    @Test func theActionLabelReachesFourPointFiveToOneWithIncreaseContrastInLightAndDark() throws {
        try DockMagnifyContrastChild.child.run("increased")
    }
}

private enum DockMagnifyContrastChild {
    static let child = DockMagnifyChild(name: "contrast", scenarios: [
        ("action", "Contrast.action(increased: false)"), ("increased", "Contrast.action(increased: true)")],
        body: body, seams: false)

    static let body = #"""
        @MainActor enum Contrast {
            static func components(_ color: NSColor) -> (Double, Double, Double, Double) {
                let rgb = color.usingColorSpace(.deviceRGB)!
                return (Double(rgb.redComponent), Double(rgb.greenComponent), Double(rgb.blueComponent), Double(rgb.alphaComponent))
            }

            static func luminance(_ rgb: (Double, Double, Double)) -> Double {
                func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
                return 0.2126 * linear(rgb.0) + 0.7152 * linear(rgb.1) + 0.0722 * linear(rgb.2)
            }

            static func mixed(_ foreground: NSColor, over background: (Double, Double, Double)) -> (Double, Double, Double) {
                let f = components(foreground)
                return (f.0 * f.3 + background.0 * (1 - f.3), f.1 * f.3 + background.1 * (1 - f.3), f.2 * f.3 + background.2 * (1 - f.3))
            }

            static func ratio(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
                let x = luminance(a), y = luminance(b)
                return (max(x, y) + 0.05) / (min(x, y) + 0.05)
            }

            static func action(increased: Bool) {
                for (name, label) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
                    let appearance = NSAppearance(named: name)!
                    appearance.performAsCurrentDrawingAppearance {
                        let palette = CandidateView.palette(appearance: appearance, increaseContrast: increased)
                        let panel = components(CandidateView.background)
                        let highlight = mixed(palette.selectedFill, over: (panel.0, panel.1, panel.2))
                        let ink = mixed(palette.selectedInk, over: highlight)
                        let seen = ratio(ink, highlight)
                        Check.expect(seen >= 4.5, "\(label) increaseContrast=\(increased): action label over the selected highlight expected at least 4.5:1, saw \(seen)")
                    }
                }
            }
        }

        """#
}
