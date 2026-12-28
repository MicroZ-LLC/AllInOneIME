import AllInOneIMEMac
import AppKit
import SwiftUI

struct KeyCap: View, Animatable {
    let symbol: String
    var size: CGFloat
    var width: CGFloat?
    var alone: CGFloat = 0
    var pressed = false
    var hovering = false
    var chosen = false
    var dimmed = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.keyDrops) private var drops
    @Environment(\.keyIndex) private var index
    @Environment(\.keyChangesInBurst) private var changesInBurst
    @Environment(\.isLightOnWords) private var isLightOnWords

    static let chosenDepth: CGFloat = 1.5
    static let ring = (width: CGFloat(2), gap: CGFloat(1))
    static let side = (standing: CGFloat(1.5), down: CGFloat(0.5))

    var animatableData: CGFloat {
        get { alone }
        set { alone = newValue }
    }

    static func legendInset(keySize: CGFloat) -> CGFloat { max(1.5, keySize * 0.08) }

    static func legendPointSize(_ legend: String, keySize: CGFloat) -> CGFloat {
        let largest = keySize * 0.3
        let room = keySize - 2 * legendInset(keySize: keySize)
        func width(_ size: CGFloat) -> CGFloat {
            (legend as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size)]).width
        }
        var size = max(largest, 1)
        let full = width(size)
        if full > room, full > 0 { size *= room / full }
        while size > 0.5, width(size) > room { size *= 0.95 }
        return max(size, 0.5)
    }

    static let wordLegendWeight = NSFont.Weight.medium

    static func wordLegendPointSize(_ legend: String, keySize: CGFloat, width: CGFloat) -> CGFloat {
        let room = width - 2 * legendInset(keySize: keySize)
        func measured(_ size: CGFloat) -> CGFloat {
            (legend as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: wordLegendWeight)]).width
        }
        var size = max(11, keySize * 0.3)
        let full = measured(size)
        if full > room, full > 0 { size *= room / full }
        while size > 0.5, measured(size) > room { size *= 0.95 }
        return max(size, 0.5)
    }

    static let spaceSymbol = "␣"
    static let smallestWordSize: CGFloat = 8

    static func spaceLegend(_ word: String, keySize: CGFloat) -> String {
        legendPointSize(word, keySize: keySize) >= smallestWordSize ? word : spaceSymbol
    }

    static func hairline(displayScale: CGFloat) -> CGFloat { displayScale >= 1 ? 1 / displayScale : 1 }

    private var keyWidth: CGFloat { width ?? size }

    private var mark: CGFloat { chosen ? min(1, max(0, 1 - alone) / 0.45) : 0 }

    var body: some View {
        let radius = size * 0.1
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let down = max(pressed ? Self.chosenDepth : 0, Self.chosenDepth * mark)
        let standing = 1 - down / Self.chosenDepth
        let hairline = Self.hairline(displayScale: displayScale)
        ZStack {
            shape.fill(sideColor).offset(y: Self.side.down + (Self.side.standing - Self.side.down) * standing)
            face(shape)
            shape.inset(by: -hairline / 2).stroke(Color.black.opacity(dark ? 0.8 : 0.18), lineWidth: hairline)
        }
        .frame(width: keyWidth, height: size)
        .shadow(color: .black.opacity((dark ? 0.5 : 0.18) * standing), radius: 1.5, y: 2)
        .overlay {
            if chosen {
                let out = Self.ring.gap + Self.ring.width
                RoundedRectangle(cornerRadius: radius + out, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: Self.ring.width).padding(-out)
                    .opacity(mark)
            }
        }
        .offset(y: down + drop)
        .opacity(isLightOnWords ? 0 : 1)
        .animation(.spring(response: 0.18, dampingFraction: 0.8), value: symbol)
    }

    private var dark: Bool { scheme == .dark }

    private var drop: CGFloat { drops.flatMap { $0.indices.contains(index) ? $0[index] : nil } ?? 0 }

    private func face(_ shape: RoundedRectangle) -> some View {
        ZStack {
            shape.fill(LinearGradient(colors: faceColors, startPoint: .top, endPoint: .bottom))
            if dark {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.12), .white.opacity(0)], startPoint: .top,
                                                  endPoint: UnitPoint(x: 0.5, y: 0.2)), lineWidth: 0.75)
            }
            KeyLegends(symbol: symbol, keySize: size, width: keyWidth, alone: alone, ink: ink, accent: mark, weight: weight)
                .opacity(drops != nil ? 0 : dimmed ? 0.35 : 1)
                .id(symbol)
                .transition(legendChange)
        }
        .frame(width: keyWidth, height: size)
        .clipShape(shape)
    }

    private var legendChange: AnyTransition {
        if changesInBurst { return .identity }
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .offset(y: -size * 0.4).combined(with: .opacity), removal: .offset(y: size * 0.4).combined(with: .opacity))
    }

    private var weight: NSFont.Weight { Self.weight(size: size, displayScale: displayScale) }

    static func weight(size: CGFloat, displayScale: CGFloat) -> NSFont.Weight { size * displayScale >= 100 ? .light : .regular }

    private var faceColors: [Color] {
        let lift = hovering ? (dark ? 0.035 : 0.02) : 0
        return MagicKeyPalette.keyFaces(dark: dark).map {
            Color(red: min(1, $0.red + lift), green: min(1, $0.green + lift), blue: min(1, $0.blue + lift))
        }
    }

    private var sideColor: Color {
        dark ? Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x16 / 255)
             : Color(red: 0xB9 / 255, green: 0xBB / 255, blue: 0xC0 / 255)
    }

    private var ink: Color {
        dark ? Color(red: 0xE8 / 255, green: 0xE8 / 255, blue: 0xEA / 255)
             : Color(red: 0x3A / 255, green: 0x3A / 255, blue: 0x3C / 255)
    }
}

private struct KeyLegends: View {
    let symbol: String
    let keySize: CGFloat
    let width: CGFloat
    let alone: CGFloat
    let ink: Color
    let accent: CGFloat
    let weight: NSFont.Weight

    var body: some View {
        if symbol.count > 1 {
            KeyLegend.outline(symbol, size: KeyCap.wordLegendPointSize(symbol, keySize: keySize, width: width),
                              weight: KeyCap.wordLegendWeight, onLine: false)
                .offsetBy(dx: width / 2, dy: keySize / 2)
                .fill(ink)
                .frame(width: width, height: keySize)
        } else {
            outlined
        }
    }

    @ViewBuilder private var outlined: some View {
        let (upper, lower) = MagicKeyNames.legends(symbol)
        let way = min(max(alone, 0), 1)
        let (wiped, moved) = (min(1, way / 0.55), max(0, way - 0.15) / 0.85)
        let printed = (upper: max(10.5, keySize * 15 / 48), lower: max(8.5, keySize * 12 / 48))
        let from = (size: printed.upper * MagicKeyNames.scale(upper), y: keySize * 0.325)
        let to = (size: keySize * 0.6 * MagicKeyNames.scale(upper, alone: true), y: keySize / 2)
        ZStack {
            if wiped < 1 {
                legend(lower, size: printed.lower * MagicKeyNames.scale(lower), y: keySize * 0.71)
                    .opacity(0.75 * (1 - 0.4 * wiped))
                    .mask {
                        Rectangle().fill(LinearGradient(colors: [.clear, .black],
                                                        startPoint: UnitPoint(x: wiped * 1.3 - 0.3, y: 0.5),
                                                        endPoint: UnitPoint(x: wiped * 1.3, y: 0.5)))
                    }
            }
            legend(upper, size: from.size + (to.size - from.size) * moved, y: from.y + (to.y - from.y) * moved)
        }
        .frame(width: width, height: keySize)
    }

    private func legend(_ text: String, size: CGFloat, y: CGFloat) -> some View {
        let shape = KeyLegend.outline(text, size: size, weight: weight, onLine: MagicKeyNames.onLine(text))
            .offsetBy(dx: width / 2, dy: y)
        return ZStack {
            if accent < 1 { shape.fill(ink) }
            if accent > 0 {
                ZStack {
                    shape.fill(Color.accentColor)
                    shape.fill(ink).opacity(0.25)
                }
                .compositingGroup()
                .opacity(accent)
            }
        }
    }
}

enum KeyLegend {
    static func alone(_ symbol: String, keySize: CGFloat, width: CGFloat, weight: NSFont.Weight) -> Path {
        guard symbol.count == 1 else {
            return outline(symbol, size: KeyCap.wordLegendPointSize(symbol, keySize: keySize, width: width), weight: KeyCap.wordLegendWeight)
        }
        return outline(symbol, size: keySize * 0.6 * MagicKeyNames.scale(symbol, alone: true), weight: weight, onLine: MagicKeyNames.onLine(symbol))
    }

    static func outline(_ text: String, size: CGFloat, weight: NSFont.Weight, onLine: Bool = false) -> Path {
        if text == KeyCap.spaceSymbol, !onLine, let vector = vectorBox(size: size, weight: weight) { return vector }
        let font = drawingFont(for: text, size: size, weight: weight)
        guard let path = glyphPath(text, font: font) else { return Path() }
        let box = path.boundingBoxOfPath
        return Path(path).offsetBy(dx: -box.midX, dy: onLine ? CTFontGetCapHeight(font) / 2 : -box.midY)
    }

    private static func vectorBox(size: CGFloat, weight: NSFont.Weight) -> Path? {
        var metrics = OpenBoxGlyph.metrics(size: size, weight: weight)
        guard metrics.width > 0, metrics.height > 0 else { return nil }
        metrics.width *= OpenBoxGlyph.keycapWidthFactor
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -metrics.width / 2, ty: metrics.optionHeight / 2)
        return OpenBoxGlyph.path(metrics).copy(using: &flip).map { Path($0) }
    }

    private static func glyphPath(_ text: String, font: CTFont) -> CGPath? {
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        guard CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count) else { return nil }
        var advances = [CGSize](repeating: .zero, count: glyphs.count)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, glyphs.count)
        let path = CGMutablePath()
        var x: CGFloat = 0
        for (glyph, advance) in zip(glyphs, advances) {
            if let outline = CTFontCreatePathForGlyph(font, glyph, nil) {
                path.addPath(outline, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x, ty: 0))
            }
            x += advance.width
        }
        let box = path.boundingBoxOfPath
        guard !box.isNull, [box.minX, box.minY, box.width, box.height].allSatisfy(\.isFinite) else { return nil }
        return path
    }

    private static func drawingFont(for text: String, size: CGFloat, weight: NSFont.Weight) -> CTFont {
        let font = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        if CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count) { return font }
        return CTFontCreateForString(font, text as CFString, CFRange(location: 0, length: characters.count))
    }
}

private struct KeyDrops: EnvironmentKey {
    static let defaultValue: [CGFloat]? = nil
}

private struct KeyIndex: EnvironmentKey {
    static let defaultValue = 0
}

private struct KeyChangesInBurst: EnvironmentKey {
    static let defaultValue = false
}

private struct IsLightOnWords: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isLightOnWords: Bool {
        get { self[IsLightOnWords.self] }
        set { self[IsLightOnWords.self] = newValue }
    }

    var keyChangesInBurst: Bool {
        get { self[KeyChangesInBurst.self] }
        set { self[KeyChangesInBurst.self] = newValue }
    }

    var keyDrops: [CGFloat]? {
        get { self[KeyDrops.self] }
        set { self[KeyDrops.self] = newValue }
    }

    var keyIndex: Int {
        get { self[KeyIndex.self] }
        set { self[KeyIndex.self] = newValue }
    }
}

extension View {
    func keyboardFrame(padding: CGFloat, keySize: CGFloat) -> some View {
        self.padding(padding).background { KeyboardFrame(radius: keySize * 0.1 + padding * 0.5) }
    }
}

private struct KeyboardFrame: View {
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        let hairline = KeyCap.hairline(displayScale: displayScale)
        let colors = dark ? [Self.gray(0x55, blue: 0x5A), Self.gray(0x48, blue: 0x4C)]
                          : [Self.gray(0xDC, blue: 0xDA), Self.gray(0xD8, blue: 0xD6)]
        shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.inset(by: hairline)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.2 : 0.95), .white.opacity(0)],
                                                 startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.2)), lineWidth: hairline)
            }
            .overlay {
                shape.strokeBorder(dark ? Color.black.opacity(0.3) : Self.gray(0xC4, blue: 0xC2), lineWidth: hairline)
            }
    }

    private static func gray(_ value: Int, blue: Int) -> Color {
        Color(red: Double(value) / 255, green: Double(value) / 255, blue: Double(blue) / 255)
    }
}
