import AppKit
import SwiftUI

/// A key of a Mac keyboard (Magic Keyboard, MacBook) seen from above: near square, its corners rounded a little, its
/// face flat, white in light mode and near-black in dark, a thin blue-grey outline all around it (the key's wall,
/// deepest at the bottom), and almost no shadow. Printed on it as on the real key, thin and cool grey, the shifted symbol
/// small on top and a little lighter, the base one under it (`MagicKeyNames.legends`), in SF Pro; or the symbol alone,
/// large and centered, as the magic key shows it (`alone`). Pressed, the face sinks onto its wall. The one in use among
/// others is ringed in the accent color, printed in it, and held down a little lower than the others; turning into the
/// magic key, which is none of these, it lets them go as it ends. New legends roll in from above (with Reduce Motion,
/// fade in).
struct KeyCap: View, Animatable {
    let symbol: String
    var size: CGFloat
    /// 0: both legends, as the key is printed; 1: the symbol alone, large and centered, as the magic key shows it (and a
    /// key too small to read two on); between, a key turning into the magic key (`KeyLegends`).
    var alone: CGFloat = 0
    var pressed = false
    /// Under the pointer: the face a little lighter.
    var hovering = false
    /// The one in use among others (`MagicKeyRow`): ringed and printed in the accent color, held down.
    var chosen = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How much lower than the others the one in use stands, held down.
    static let chosenDepth: CGFloat = 1.5
    /// The ring around the one in use: its width, and its gap to the key.
    static let ring = (width: CGFloat(2), gap: CGFloat(1))

    var animatableData: CGFloat {
        get { alone }
        set { alone = newValue }
    }

    /// How much the one in use shows as such (ring, accent, held down): all of it until, turning into the magic key, it
    /// is past half way; none at the end.
    private var mark: CGFloat { chosen ? min(1, max(0, 1 - alone) / 0.45) : 0 }

    var body: some View {
        let radius = size * 0.1
        // The wall's line, all around: 0.75 pt, or a whole pixel on a 1x screen, where less would fade; thicker below.
        let wall = max(0.75, 1 / displayScale, size * 0.018)
        let (top, bottom) = (wall, wall * 1.6)
        // Pressed: the face onto its wall, lower by about a point, the top of the wall showing above it.
        let sink = pressed ? min(1, bottom - 0.3) : 0
        let face = (width: size - 2 * wall, height: size - top - bottom)
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(wallStyle)
            self.face(width: face.width, height: face.height, radius: radius - wall)
                .offset(y: top + sink)
        }
        .frame(width: size, height: size)
        .overlay {
            if chosen {
                let out = Self.ring.gap + Self.ring.width
                RoundedRectangle(cornerRadius: radius + out, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: Self.ring.width).padding(-out)
                    .opacity(mark)
            }
        }
        // Held down or pressed: no shadow under it, the one in use lower than the others.
        .offset(y: Self.chosenDepth * mark)
        .shadow(color: shadow, radius: pressed || chosen ? 0 : 0.5, y: pressed || chosen ? 0 : 0.5)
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
            KeyLegends(symbol: symbol, keySize: size, width: width, height: height, alone: alone, ink: ink, accent: mark,
                       weight: weight)
                .id(symbol)
                .transition(reduceMotion ? .opacity
                                         : .asymmetric(insertion: .offset(y: -size * 0.4).combined(with: .opacity),
                                                       removal: .offset(y: size * 0.4).combined(with: .opacity)))
        }
        .frame(width: width, height: height)
        .clipShape(shape)
    }

    /// As thin as Apple prints them and still sharp: light on a key large on the screen (the big one at 2x), regular on a
    /// smaller one or at 1x, where light thins to a grey line. The one in use alike: its color and ring mark it.
    private var weight: NSFont.Weight { size * displayScale >= 100 ? .light : .regular }

    private var faceColors: [Color] {
        let lift = hovering ? (dark ? 0.035 : 0.02) : 0
        // Dark: #28282B to #1F1F22, black keys' faint blue.
        let (top, bottom, blue) = dark ? (0x28 / 255.0, 0x1F / 255.0, 3 / 255.0) : (0.98, 0.945, 0)
        return [top, bottom].map { Color(red: min(1, $0 + lift), green: min(1, $0 + lift), blue: min(1, $0 + blue + lift)) }
    }

    /// The key's wall seen from above: a blue-grey line all around, darkest along the bottom; lighter on a key pressed
    /// (less of it shows).
    private var wallStyle: LinearGradient {
        let colors: [Color]
        if dark {
            colors = [.black.opacity(pressed ? 0.55 : 0.7), .black.opacity(pressed ? 0.7 : 0.95)]
        } else {
            let wall = Color(red: 0x3E / 255, green: 0x4A / 255, blue: 0x55 / 255)
            colors = [wall.opacity(pressed ? 0.32 : 0.46), wall.opacity(pressed ? 0.5 : 0.76)]
        }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    private var ink: Color {
        // Light: Apple's cool grey, #555B63.
        dark ? Color(white: 0.9) : Color(red: 0x55 / 255, green: 0x5B / 255, blue: 0x63 / 255)
    }

    private var shadow: Color {
        pressed || chosen ? .clear : .black.opacity(dark ? 0.5 : 0.12)
    }
}

/// A key's legends on its face, `alone` of the way from both (0, as the key is printed: the shifted symbol about 30 % of
/// the key high and a little lighter, over the base one about 38 %) to the symbol alone (1: about 60 %, centered, as the
/// magic key shows it). On the way the base legend is wiped away from the left as it fades, in the first 55 %, and the
/// symbol, from 15 % on, as the base one makes room, slides to the middle and grows: a key of the row turning into the
/// magic key. Each legend is centered on what it draws, not on the font's line (`KeyLegend`), but for a mark the font
/// sets high on its line (`MagicKeyNames.onLine`); `accent` of the way from `ink` to the accent color.
private struct KeyLegends: View {
    let symbol: String
    let keySize: CGFloat
    let width: CGFloat
    let height: CGFloat
    let alone: CGFloat
    let ink: Color
    let accent: CGFloat
    let weight: NSFont.Weight

    var body: some View {
        let (upper, lower) = MagicKeyNames.legends(symbol)
        let way = min(max(alone, 0), 1)
        let (wiped, moved) = (min(1, way / 0.55), max(0, way - 0.15) / 0.85)
        let from = (size: keySize * 0.3 * MagicKeyNames.scale(upper), y: height * 0.31)
        let to = (size: keySize * 0.6 * MagicKeyNames.scale(upper, alone: true), y: height / 2)
        ZStack {
            if wiped < 1 {
                legend(lower, size: keySize * 0.38 * MagicKeyNames.scale(lower), y: height * 0.68)
                    .opacity(1 - 0.4 * wiped)
                    .mask {
                        // Clear left of a soft edge that sweeps across the key.
                        Rectangle().fill(LinearGradient(colors: [.clear, .black],
                                                        startPoint: UnitPoint(x: wiped * 1.3 - 0.3, y: 0.5),
                                                        endPoint: UnitPoint(x: wiped * 1.3, y: 0.5)))
                    }
            }
            legend(upper, size: from.size + (to.size - from.size) * moved, y: from.y + (to.y - from.y) * moved)
                .opacity(0.82 + 0.18 * moved)
        }
        .frame(width: width, height: height)
    }

    @ViewBuilder private func legend(_ text: String, size: CGFloat, y: CGFloat) -> some View {
        let shape = KeyLegend.outline(text, size: size, weight: weight, onLine: MagicKeyNames.onLine(text))
            .offsetBy(dx: width / 2, dy: y)
        if accent >= 1 {
            shape.fill(Color.accentColor)
        } else if accent <= 0 {
            shape.fill(ink)
        } else {
            ZStack {
                shape.fill(ink)
                shape.fill(Color.accentColor).opacity(accent)
            }
        }
    }
}

/// A key's legend as the system font draws it, as a shape: so that it can be centered on what it draws (the font sets
/// ~ and * high on the line and | low), which a `Text` can't be.
enum KeyLegend {
    /// `text`'s outline in the system font at `size`, the middle of what it draws at (0, 0), y down; `onLine`: centered
    /// across but set on its line as text is, the middle of the font's capitals at 0.
    static func outline(_ text: String, size: CGFloat, weight: NSFont.Weight, onLine: Bool = false) -> Path {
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
        return Path(path).offsetBy(dx: -box.midX, dy: onLine ? CTFontGetCapHeight(font) / 2 : -box.midY)
    }
}

extension View {
    /// On a strip of a keyboard's aluminium frame, `padding` wide around it, its corners following its keys' (`KeyCap`
    /// of `keySize`).
    func keyboardFrame(padding: CGFloat, keySize: CGFloat) -> some View {
        self.padding(padding).background { KeyboardFrame(radius: keySize * 0.1 + padding * 0.5) }
    }
}

/// The aluminium a Mac keyboard's keys sit in: light silver near the keys' white, or in dark mode space gray clearly
/// lighter than the card under it and the keys, so that they read as black keys in metal; a brighter hairline along its
/// top edge and a darker one around it, as the real frame's edge catches the light.
private struct KeyboardFrame: View {
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        let hairline = 1 / displayScale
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
