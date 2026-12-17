import AppKit
import SwiftUI

/// A key of a Mac keyboard (Magic Keyboard, MacBook) seen from above, as the owner's approved design draws it
/// (2026-12-01): near square, its corners rounded a little, its face flat, white in light mode and near-black in dark,
/// a hairline around it, its side a little darker showing under its face, and a soft shadow under it. Printed on it as on
/// the real key, in SF Pro, the shifted symbol on top and the base one under it, smaller and a little lighter
/// (`MagicKeyNames.legends`); or the symbol alone, large and centered, as the magic key shows it (`alone`). Pressed, the
/// face goes down onto its side. The one in use among others is ringed in the accent color, printed in it, and held down
/// lower than the others; turning into the magic key, which is none of these, it lets them go as it ends. A key the magic
/// key can't be (`dimmed`) has its legends faded. New legends roll in from above (with Reduce Motion, fade in).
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
    /// A key of the row the magic key can't be (`MagicKeyPicker.canChoose`): its legends faded.
    var dimmed = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How much lower than the others the one in use stands, held down; a click presses a key down this far too.
    static let chosenDepth: CGFloat = 1.5
    /// The ring around the one in use: its width, and its gap to the key.
    static let ring = (width: CGFloat(2), gap: CGFloat(1))
    /// The key's side showing under its face: standing, and held or pressed down.
    static let side = (standing: CGFloat(1.5), down: CGFloat(0.5))

    var animatableData: CGFloat {
        get { alone }
        set { alone = newValue }
    }

    /// A line one pixel wide at `displayScale`: 0.5 pt at 2x, a whole point at 1x and at a scale that isn't one (0, or
    /// not a number), so that a line is never infinitely wide.
    static func hairline(displayScale: CGFloat) -> CGFloat { displayScale >= 1 ? 1 / displayScale : 1 }

    /// How much the one in use shows as such (ring, accent, held down): all of it until, turning into the magic key, it
    /// is past half way; none at the end.
    private var mark: CGFloat { chosen ? min(1, max(0, 1 - alone) / 0.45) : 0 }

    var body: some View {
        let radius = size * 0.1
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        // Down: pressed, or held down as the one in use; less of its side shows, and no shadow.
        let down = max(pressed ? Self.chosenDepth : 0, Self.chosenDepth * mark)
        let standing = 1 - down / Self.chosenDepth
        let hairline = Self.hairline(displayScale: displayScale)
        ZStack {
            shape.fill(sideColor).offset(y: Self.side.down + (Self.side.standing - Self.side.down) * standing)
            face(shape)
            shape.inset(by: -hairline / 2).stroke(Color.black.opacity(dark ? 0.8 : 0.18), lineWidth: hairline)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity((dark ? 0.5 : 0.18) * standing), radius: 1.5, y: 2)
        .overlay {
            if chosen {
                let out = Self.ring.gap + Self.ring.width
                RoundedRectangle(cornerRadius: radius + out, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: Self.ring.width).padding(-out)
                    .opacity(mark)
            }
        }
        .offset(y: down)
        .animation(.spring(response: 0.18, dampingFraction: 0.8), value: symbol)
    }

    private var dark: Bool { scheme == .dark }

    private func face(_ shape: RoundedRectangle) -> some View {
        ZStack {
            shape.fill(LinearGradient(colors: faceColors, startPoint: .top, endPoint: .bottom))
            // Dark keys catch the light along their top rim.
            if dark {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.12), .white.opacity(0)], startPoint: .top,
                                                  endPoint: UnitPoint(x: 0.5, y: 0.2)), lineWidth: 0.75)
            }
            KeyLegends(symbol: symbol, keySize: size, alone: alone, ink: ink, accent: mark, weight: weight)
                .opacity(dimmed ? 0.35 : 1)
                .id(symbol)
                .transition(reduceMotion ? .opacity
                                         : .asymmetric(insertion: .offset(y: -size * 0.4).combined(with: .opacity),
                                                       removal: .offset(y: size * 0.4).combined(with: .opacity)))
        }
        .frame(width: size, height: size)
        .clipShape(shape)
    }

    /// As thin as Apple prints them and still sharp: light on a key large on the screen (the big one at 2x), regular on a
    /// smaller one or at 1x, where light thins to a grey line. The one in use alike: its color and ring mark it.
    private var weight: NSFont.Weight { size * displayScale >= 100 ? .light : .regular }

    private var faceColors: [Color] {
        let lift = hovering ? (dark ? 0.035 : 0.02) : 0
        // Light: white to #F4F4F5; dark: #28282B to #1F1F22, black keys' faint blue.
        let (top, bottom, blue) = dark ? (0x28 / 255.0, 0x1F / 255.0, 3 / 255.0) : (1, 0xF4 / 255.0, 1 / 255.0)
        return [top, bottom].map { Color(red: min(1, $0 + lift), green: min(1, $0 + lift), blue: min(1, $0 + blue + lift)) }
    }

    /// The key's side, under its face: #B9BBC0, or near-black #141416.
    private var sideColor: Color {
        dark ? Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x16 / 255)
             : Color(red: 0xB9 / 255, green: 0xBB / 255, blue: 0xC0 / 255)
    }

    private var ink: Color {
        // #3A3A3C, or #E8E8EA on a dark key.
        dark ? Color(red: 0xE8 / 255, green: 0xE8 / 255, blue: 0xEA / 255)
             : Color(red: 0x3A / 255, green: 0x3A / 255, blue: 0x3C / 255)
    }
}

/// A key's legends on its face, `alone` of the way from both (0, as the key is printed and as the owner's approved
/// design sizes them on a 48 pt key: the shifted symbol 15 pt, its middle a third of the way down, over the base one
/// 12 pt and a little lighter, its middle 71 % down; ~ 20 pt and ` 15 pt, small marks; on a smaller key no smaller than
/// 10.5 and 8.5 pt) to the symbol alone (1: about 60 % of the key, centered, as the magic key shows it). On the way the
/// base legend is wiped away from the left as it fades, in the first 55 %, and the symbol, from 15 % on, as the base
/// one makes room, slides to the middle and grows: a key of the row turning into the magic key. Each legend is centered
/// on what it draws, not on the font's line (`KeyLegend`), but for a mark the font sets on its line
/// (`MagicKeyNames.onLine`); `accent` of the way from `ink` to the accent color.
private struct KeyLegends: View {
    let symbol: String
    let keySize: CGFloat
    let alone: CGFloat
    let ink: Color
    let accent: CGFloat
    let weight: NSFont.Weight

    var body: some View {
        let (upper, lower) = MagicKeyNames.legends(symbol)
        let way = min(max(alone, 0), 1)
        let (wiped, moved) = (min(1, way / 0.55), max(0, way - 0.15) / 0.85)
        // Never smaller than 10.5 and 8.5 pt, to be read at 1x on the small keys of a narrow window.
        let printed = (upper: max(10.5, keySize * 15 / 48), lower: max(8.5, keySize * 12 / 48))
        let from = (size: printed.upper * MagicKeyNames.scale(upper), y: keySize * 0.325)
        let to = (size: keySize * 0.6 * MagicKeyNames.scale(upper, alone: true), y: keySize / 2)
        ZStack {
            if wiped < 1 {
                legend(lower, size: printed.lower * MagicKeyNames.scale(lower), y: keySize * 0.71)
                    .opacity(0.75 * (1 - 0.4 * wiped))
                    .mask {
                        // Clear left of a soft edge that sweeps across the key.
                        Rectangle().fill(LinearGradient(colors: [.clear, .black],
                                                        startPoint: UnitPoint(x: wiped * 1.3 - 0.3, y: 0.5),
                                                        endPoint: UnitPoint(x: wiped * 1.3, y: 0.5)))
                    }
            }
            legend(upper, size: from.size + (to.size - from.size) * moved, y: from.y + (to.y - from.y) * moved)
        }
        .frame(width: keySize, height: keySize)
    }

    private func legend(_ text: String, size: CGFloat, y: CGFloat) -> some View {
        let shape = KeyLegend.outline(text, size: size, weight: weight, onLine: MagicKeyNames.onLine(text))
            .offsetBy(dx: keySize / 2, dy: y)
        return ZStack {
            if accent < 1 { shape.fill(ink) }
            if accent > 0 {
                ZStack {
                    shape.fill(Color.accentColor)
                    // A quarter of the way to the ink, as the design prints the one in use (#0A6CDB, dark #6CB6FF): a
                    // thin mark such as ~ reads as well as the others, darker than the ring on a light key, lighter on a
                    // dark one.
                    shape.fill(ink).opacity(0.25)
                }
                .compositingGroup()
                .opacity(accent)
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
        // Nothing drawn (" ", or a character the font has no outline for): no box to center on (`CGRect.null`, its corner
        // at infinity), so no shape, rather than one moved out to infinity.
        guard !box.isNull, [box.minX, box.minY, box.width, box.height].allSatisfy(\.isFinite) else { return Path() }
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
