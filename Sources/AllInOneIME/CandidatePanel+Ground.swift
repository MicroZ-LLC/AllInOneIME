import AllInOneIMEMac
import AppKit

extension CandidateView {
    static let lightGlassBase = NSColor(white: PanelGround.base(dark: false).white, alpha: PanelGround.base(dark: false).alpha)

    static var reducesTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
    static var seesThrough: Bool { !increasesContrast && !reducesTransparency }

    static func glassGround(dark: Bool) -> NSColor? { dark ? glassBase : seesThrough ? lightGlassBase : nil }

    static func fillGround(_ shape: NSBezierPath, solid: Bool, dark: Bool) {
        guard let color = solid ? background : glassGround(dark: dark) else { return }
        color.setFill()
        shape.fill()
    }

    static let quietText = NSColor(name: "AllInOneIMEQuietText") { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        var secondary = NSColor.gray
        appearance.performAsCurrentDrawingAppearance {
            secondary = NSColor.secondaryLabelColor.usingColorSpace(.sRGB) ?? .gray
        }
        let white = dark ? 0.16 : 0.995, alpha = Double(secondary.alphaComponent)
        let over = { (channel: CGFloat) in Double(channel) * alpha + white * (1 - alpha) }
        let start = MagicKeyPalette.RGB(red: over(secondary.redComponent), green: over(secondary.greenComponent), blue: over(secondary.blueComponent))
        let ink = MagicKeyPalette.legible(start, on: MagicKeyPalette.quietBackdrops(dark: dark), minimum: 4.5, dark: dark)
        return NSColor(srgbRed: ink.red, green: ink.green, blue: ink.blue, alpha: 1)
    }

    static var quietNow: NSColor { increasesContrast ? .secondaryLabelColor : seesThrough ? groundedQuiet : quietText }

    static var groundedQuiet: NSColor {
        let accent = PanelGround.RGB(.controlAccentColor), key = [accent.red, accent.green, accent.blue]
        if let made = groundedQuiets[key] { return made }
        let made = NSColor(name: "AllInOneIMEPanelQuiet \(key)") { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let start = PanelGround.RGB(quietText, in: appearance)
            return NSColor(MagicKeyPalette.legible(start, on: quietGrounds(accent: accent, dark: dark), minimum: PanelGround.textContrast, dark: dark))
        }
        groundedQuiets[key] = made
        return made
    }
    private static var groundedQuiets: [[Double]: NSColor] = [:]

    private static func quietGrounds(accent: PanelGround.RGB, dark: Bool) -> [PanelGround.RGB] {
        let plain = PanelGround.behindText(dark: dark, seesThrough: true), ink = PanelGround.gray(dark ? 1 : 0)
        let rows = plain + PanelGround.layer(accent, dark ? 0.12 : 0.07, over: plain)
        let keycaps = PanelGround.layer(ink, dark ? 0.1 : 0.06, over: rows), badges = PanelGround.layer(ink, dark ? 0.12 : 0.07, over: plain)
        return rows + keycaps + badges + PanelGround.layer(accent, dark ? 0.24 : 0.12, over: plain)
    }

    func quietInk(selected: Bool) -> NSColor { selected && Self.seesThrough ? palette.selectedComment : Self.quietNow }

    static func actionKeycapAlpha(dark: Bool) -> CGFloat { dark ? 0.22 : 0.12 }

    static func chosenGrounds(_ tint: (color: NSColor, alpha: CGFloat), dark: Bool) -> [NSColor] {
        guard seesThrough else { return [] }
        return PanelGround.layer(PanelGround.RGB(tint.color), Double(tint.alpha), over: PanelGround.behindText(dark: dark, seesThrough: true)).map(NSColor.init)
    }

    func rowGrounds(selected: Bool) -> [PanelGround.RGB] {
        let plain = PanelGround.behindText(dark: isDark, seesThrough: Self.seesThrough)
        if selected {
            let fill = palette.selectedFill
            return PanelGround.layer(PanelGround.RGB(fill, in: effectiveAppearance), Double(fill.alphaComponent), over: plain)
        }
        guard Self.seesThrough else { return plain }
        return plain + PanelGround.layer(PanelGround.RGB(.controlAccentColor, in: effectiveAppearance), isDark ? 0.12 : 0.07, over: plain)
    }

    private func legible(_ ink: NSColor, filled fill: NSColor, _ alpha: Double, selected: Bool) -> NSColor {
        let start = PanelGround.RGB(ink, in: effectiveAppearance)
        let grounds = PanelGround.layer(PanelGround.RGB(fill, in: effectiveAppearance), alpha, over: rowGrounds(selected: selected))
        return NSColor(MagicKeyPalette.legible(start, on: grounds, minimum: PanelGround.textContrast, dark: isDark))
    }

    func badgeInk(selected: Bool) -> NSColor {
        let ink = Self.accentInk(dark: isDark)
        return Self.seesThrough ? legible(ink, filled: .controlAccentColor, isDark ? 0.24 : 0.12, selected: selected) : ink
    }

    static var accentTint: NSColor {
        guard seesThrough else { return .controlAccentColor }
        return NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua, accent = PanelGround.RGB(.controlAccentColor, in: appearance)
            let behind = PanelGround.layer(accent, 0.14, over: PanelGround.behindText(dark: dark, seesThrough: true))
            return NSColor(MagicKeyPalette.legible(accent, on: behind, minimum: PanelGround.textContrast, dark: dark))
        }
    }

    static var errorInk: NSColor { seesThrough ? groundedError : .systemRed }

    private static let groundedError = NSColor(name: "AllInOneIMEPanelError") { appearance in
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(MagicKeyPalette.legible(MagicKeyPalette.problemText(dark: dark), on: PanelGround.behindText(dark: dark, seesThrough: true),
                                               minimum: PanelGround.textContrast, dark: dark))
    }

    func tagColors(_ tint: String, selected: Bool, dark: Bool) -> (fill: NSColor, ink: NSColor) {
        let hue: NSColor? = switch tint {
        case "POLISH": .systemOrange
        case "CONCISE": .systemGreen
        case "FORMAL": .systemIndigo
        default: nil
        }
        guard let hue = hue?.usingColorSpace(.sRGB) else {
            let alpha = dark ? 0.1 : 0.06, ink = quietInk(selected: selected)
            return (NSColor.labelColor.withAlphaComponent(alpha),
                    Self.seesThrough ? legible(ink, filled: dark ? .white : .black, alpha, selected: selected) : ink)
        }
        let ink = dark ? hue.blended(withFraction: 0.3, of: .white) ?? hue : hue.blended(withFraction: 0.42, of: .black) ?? hue
        let alpha = dark ? 0.24 : 0.14
        return (hue.withAlphaComponent(alpha), Self.seesThrough ? legible(ink, filled: hue, alpha, selected: selected) : ink)
    }
}

extension NSColor {
    convenience init(_ color: PanelGround.RGB) {
        self.init(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1)
    }

    func reads(over grounds: [NSColor]) -> Bool { grounds.allSatisfy { contrastRatio(over: $0) >= PanelGround.textContrast } }
}

extension PanelGround.RGB {
    init(_ color: NSColor) {
        let srgb = color.usingColorSpace(.sRGB) ?? .gray
        self.init(red: Double(srgb.redComponent), green: Double(srgb.greenComponent), blue: Double(srgb.blueComponent))
    }

    init(_ color: NSColor, in appearance: NSAppearance) {
        var made = PanelGround.gray(0.5)
        appearance.performAsCurrentDrawingAppearance { made = PanelGround.RGB(color) }
        self = made
    }
}
