import AppKit
import SwiftUI

/// A key of a Mac keyboard (Magic Keyboard, MacBook) seen from above: near square, its corners rounded a little, its
/// face flat, white in light mode and near-black in dark, a thin dark outline around it (the key's wall, deepest at the
/// bottom), and almost no shadow. Printed on it as on the real key, the shifted symbol small on top and the base one
/// under it (`MagicKeyNames.legends`), in SF Pro. Pressed, the face sinks onto its wall. The one in use among others
/// stands as they do, its legends and outline in the accent color with a faint glow (held down and ringed, it would read
/// as the keyboard focus's ring). New legends roll in from above.
struct KeyCap: View {
    let symbol: String
    var size: CGFloat
    /// Both legends, as the key is printed; else the symbol alone, for a key too small to read two on.
    var twoLegends = true
    var pressed = false
    /// Under the pointer: the face a little lighter.
    var hovering = false
    /// The one in use among others (`MagicKeyRow`).
    var chosen = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let radius = size * 0.1
        let wall = max(0.75, size * 0.018)
        let (top, bottom) = (wall * 0.6, wall * 1.7)
        // Pressed: the face onto its wall, lower by about a point, the top of the wall showing above it.
        let sink = pressed ? min(1, bottom - 0.3) : 0
        let face = (width: size - 2 * wall, height: size - top - bottom)
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(wallStyle)
            self.face(width: face.width, height: face.height, radius: radius - wall)
                .offset(y: top + sink)
        }
        .frame(width: size, height: size)
        .shadow(color: shadow, radius: chosen ? 4 : pressed ? 0 : 0.5, y: chosen || pressed ? 0 : 0.5)
        .animation(.spring(response: 0.18, dampingFraction: 0.8), value: symbol)
    }

    private var dark: Bool { scheme == .dark }

    private func face(width: CGFloat, height: CGFloat, radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            // Flat, a shade darker toward the bottom; pressed, in the shadow of the wall above it.
            shape.fill(LinearGradient(colors: faceColors, startPoint: .top, endPoint: .bottom)
                .shadow(.inner(color: .black.opacity(pressed ? (dark ? 0.6 : 0.22) : 0), radius: 1.2, y: 1)))
            // Dark keys catch the light along their top rim.
            if dark {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0)], startPoint: .top,
                                                  endPoint: UnitPoint(x: 0.5, y: 0.3)), lineWidth: 0.75)
            }
            legends(width: width, height: height)
                .id(symbol)
                .transition(.asymmetric(insertion: .offset(y: -size * 0.4).combined(with: .opacity),
                                        removal: .offset(y: size * 0.4).combined(with: .opacity)))
        }
        .frame(width: width, height: height)
        .clipShape(shape)
    }

    /// The shifted symbol about 30 % of the key high over the base one about 38 %, each centered on its place by
    /// what it draws, not by the font's line (`KeyLegend`).
    private func legends(width: CGFloat, height: CGFloat) -> some View {
        let (upper, lower) = MagicKeyNames.legends(symbol)
        return ZStack {
            if twoLegends {
                legend(upper, size: size * 0.3, at: CGPoint(x: width / 2, y: height * 0.31))
                legend(lower, size: size * 0.38, at: CGPoint(x: width / 2, y: height * 0.68))
            } else {
                legend(symbol, size: size * 0.6, at: CGPoint(x: width / 2, y: height / 2))
            }
        }
        .frame(width: width, height: height)
    }

    private func legend(_ text: String, size fontSize: CGFloat, at point: CGPoint) -> some View {
        KeyLegend.outline(text, size: fontSize * MagicKeyNames.scale(text), weight: weight)
            .offsetBy(dx: point.x, dy: point.y)
            .fill(ink)
    }

    /// Regular, as Apple prints them (light fades on a screen's small key); heavier in the accent color.
    private var weight: NSFont.Weight { chosen ? .semibold : .regular }

    private var faceColors: [Color] {
        let lift = hovering ? (dark ? 0.035 : 0.02) : 0
        let (top, bottom) = dark ? (0.125, 0.095) : (0.98, 0.945)
        return [Color(white: min(1, top + lift)), Color(white: min(1, bottom + lift))]
    }

    /// The key's wall seen from above: a blue-grey line, strongest along the sides and the bottom; lighter on a key
    /// pressed (less of it shows).
    private var wallStyle: LinearGradient {
        let colors: [Color]
        if chosen {
            colors = [Color.accentColor.opacity(0.75), Color.accentColor]
        } else if dark {
            colors = [.black.opacity(pressed ? 0.55 : 0.7), .black.opacity(pressed ? 0.7 : 0.95)]
        } else {
            let wall = Color(red: 0x3E / 255, green: 0x4A / 255, blue: 0x55 / 255)
            colors = [wall.opacity(pressed ? 0.3 : 0.42), wall.opacity(pressed ? 0.48 : 0.72)]
        }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    private var ink: Color {
        if chosen { return .accentColor }
        return dark ? Color(white: 0.93) : Color(red: 0x55 / 255, green: 0x5B / 255, blue: 0x63 / 255)
    }

    private var shadow: Color {
        if chosen { return Color.accentColor.opacity(dark ? 0.55 : 0.45) }
        return pressed ? .clear : .black.opacity(dark ? 0.5 : 0.12)
    }
}

/// A key's legend as the system font draws it, as a shape: so that it can be centered on what it draws (the font sets
/// ~ and * high on the line and | low), which a `Text` can't be.
enum KeyLegend {
    /// `text`'s outline in the system font at `size`, the middle of what it draws at (0, 0), y down.
    static func outline(_ text: String, size: CGFloat, weight: NSFont.Weight) -> Path {
        let font = NSFont.systemFont(ofSize: size, weight: weight) as CTFont
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        guard CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count) else { return Path() }
        var advances = [CGSize](repeating: .zero, count: glyphs.count)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, glyphs.count)
        let path = CGMutablePath()
        var x: CGFloat = 0
        for (glyph, advance) in zip(glyphs, advances) {
            if let outline = CTFontCreatePathForGlyph(font, glyph, nil) {
                // The font's y goes up; the view's goes down.
                path.addPath(outline, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x, ty: 0))
            }
            x += advance.width
        }
        let box = path.boundingBoxOfPath
        return Path(path).offsetBy(dx: -box.midX, dy: -box.midY)
    }
}

extension View {
    /// On a strip of a keyboard's aluminium frame, `padding` wide around it, its corners following its keys' (`KeyCap`
    /// of `keySize`).
    func keyboardFrame(padding: CGFloat, keySize: CGFloat) -> some View {
        self.padding(padding).background { KeyboardFrame(radius: keySize * 0.1 + padding * 0.5) }
    }
}

/// The aluminium a Mac keyboard's keys sit in: light silver, or space gray in dark mode a little darker than the card
/// under it so that it reads as metal, a faint highlight along its top edge.
private struct KeyboardFrame: View {
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        let colors = dark ? [Color(red: 0.185, green: 0.185, blue: 0.2), Color(red: 0.17, green: 0.17, blue: 0.185)]
                          : [Color(red: 0.84, green: 0.84, blue: 0.83), Color(red: 0.815, green: 0.815, blue: 0.805)]
        shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.12 : 0.75), .white.opacity(0)],
                                                  startPoint: .top, endPoint: .center), lineWidth: 0.75)
            }
            .overlay { shape.stroke(.black.opacity(dark ? 0.4 : 0.1), lineWidth: 0.5) }
    }
}
