import AllInOneIMECore
import SwiftUI

/// The symbols the magic key can be (`Config.commandTriggers`), one key each in a row, the one in use raised in the
/// accent color, the default (@) marked "default" under it. A click chooses a key, pressing it. With the keyboard focus
/// on the row, ← and → move between the keys and Space or Return chooses one. VoiceOver reads the row as a radio group,
/// "Magic key", each key a radio button named in words ("tilde"), the chosen one selected.
struct MagicKeyRow: View {
    @Binding var trigger: String
    @FocusState private var focused: Bool
    /// The key ← and → are on while the row has the keyboard focus.
    @State private var cursor = 0

    /// The settings' images: the keyboard focus drawn on this key, as when picking with the keyboard (`magickey=picking`).
    static var shownCursor: String?

    private let symbols = Config.commandTriggers

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(Array(symbols.enumerated()), id: \.element) { index, symbol in
                VStack(spacing: 5) {
                    Button { choose(symbol) } label: { Text(symbol) }
                        .buttonStyle(MagicKeyButtonStyle(symbol: symbol, chosen: symbol == trigger,
                                                         ringed: ringed(index)))
                        .focusable(false)
                    // Only the default's is written: the others' space keeps the keys in a line. As wide as its key
                    // whatever its length, so the keys stay evenly spaced.
                    Text(symbol == Self.defaultSymbol ? tr("默认", "default") : " ")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary).fixedSize()
                        .frame(width: Self.keySize)
                }
            }
        }
        // In the keyboard's reach as a button is (Tab with keyboard navigation on): a click doesn't ring a key.
        .focusable(interactions: .activate)
        .focused($focused)
        .focusEffectDisabled()
        .onChange(of: focused) { if focused { cursor = symbols.firstIndex(of: trigger) ?? 0 } }
        .onKeyPress(.leftArrow) { move(-1) }
        .onKeyPress(.rightArrow) { move(1) }
        .onKeyPress(.space) { chooseCursor() }
        .onKeyPress(.return) { chooseCursor() }
        .accessibilityRepresentation {
            Picker(tr("魔法键", "Magic key"), selection: $trigger) {
                ForEach(symbols, id: \.self) { symbol in
                    Text(symbol == Self.defaultSymbol ? MagicKeyNames.spoken(symbol) + tr("（默认）", " (default)")
                                                      : MagicKeyNames.spoken(symbol)).tag(symbol)
                }
            }
            .pickerStyle(.radioGroup)
        }
    }

    private static let defaultSymbol = Config.default.commandTrigger
    static let keySize: CGFloat = 32

    private func ringed(_ index: Int) -> Bool {
        if let shown = Self.shownCursor { return symbols[index] == shown }
        return focused && cursor == index
    }

    private func move(_ step: Int) -> KeyPress.Result {
        cursor = min(max(cursor + step, 0), symbols.count - 1)
        return .handled
    }

    private func chooseCursor() -> KeyPress.Result {
        choose(symbols[cursor])
        return .handled
    }

    private func choose(_ symbol: String) {
        if let index = symbols.firstIndex(of: symbol) { cursor = index }
        withAnimation(.spring(response: 0.18, dampingFraction: 0.75)) { trigger = symbol }
    }
}

/// A key of the row: raised in the accent color when it is the one in use; its symbol in the accent color under the
/// pointer; pressed down while clicked; ringed where the keyboard focus is.
private struct MagicKeyButtonStyle: ButtonStyle {
    let symbol: String
    let chosen: Bool
    let ringed: Bool

    func makeBody(configuration: Configuration) -> some View {
        MagicKeyButton(symbol: symbol, chosen: chosen, ringed: ringed, pressed: configuration.isPressed)
    }
}

private struct MagicKeyButton: View {
    let symbol: String
    let chosen: Bool
    let ringed: Bool
    let pressed: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        KeyCap(symbol: symbol, size: MagicKeyRow.keySize, tinted: chosen, pressed: pressed, raised: chosen, highlighted: hovering && enabled)
            .overlay {
                if ringed {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3).padding(-3.5)
                }
            }
            .opacity(enabled ? 1 : 0.5)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(.spring(response: 0.14, dampingFraction: 0.6), value: pressed)
            .animation(.easeOut(duration: 0.12), value: chosen)
    }
}

/// A key as a Mac keyboard's are: its face a little lighter at the top, its darker bottom edge showing under it, a
/// soft shadow; near-white in light mode, graphite in dark, or the accent color. Pressed, the face sinks onto its edge.
/// A new symbol rolls in from above.
struct KeyCap: View {
    let symbol: String
    var size: CGFloat
    var tinted = false
    var pressed = false
    /// Its edge deeper and its shadow wider: the key in use stands up from the others.
    var raised = true
    /// The symbol in the accent color (under the pointer).
    var highlighted = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let depth = raised ? max(2.5, size * 0.05) : max(1.5, size * 0.03)
        let sink = pressed ? depth * 0.8 : 0
        let shape = RoundedRectangle(cornerRadius: size * 0.21, style: .continuous)
        ZStack(alignment: .top) {
            edge(shape)
            face(shape)
                .overlay {
                    Text(symbol)
                        .font(.system(size: size * 0.5 * MagicKeyNames.scale(symbol), weight: tinted ? .semibold : .medium,
                                      design: .rounded))
                        .foregroundStyle(ink)
                        .offset(y: MagicKeyNames.nudge(symbol) * size)
                        .id(symbol)
                        .transition(.asymmetric(insertion: .offset(y: -size * 0.4).combined(with: .opacity),
                                                removal: .offset(y: size * 0.4).combined(with: .opacity)))
                }
                .clipShape(shape)
                .padding(.top, sink)
                .padding(.bottom, depth - sink)
        }
        .frame(width: size, height: size)
        // A tight shadow where the key meets the panel, and a soft one around it while it stands up.
        .shadow(color: .black.opacity(dark ? 0.6 : 0.14), radius: 0.5, y: 0.5)
        .shadow(color: shadow, radius: raised && !pressed ? 3 : 1, y: raised && !pressed ? 1.5 : 0.5)
        .animation(.spring(response: 0.18, dampingFraction: 0.8), value: symbol)
    }

    private var dark: Bool { scheme == .dark }

    private func face(_ shape: RoundedRectangle) -> some View {
        let colors: [Color] = dark ? [Color(white: 0.33), Color(white: 0.27)] : [Color(white: 1), Color(white: 0.955)]
        return ZStack {
            if tinted {
                shape.fill(Color.accentColor)
                shape.fill(LinearGradient(colors: [.white.opacity(0.2), .clear], startPoint: .top, endPoint: .bottom))
            } else {
                shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            }
            // A thin rim, lighter along the top as light falls on a key.
            shape.strokeBorder(LinearGradient(colors: rim, startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
        }
    }

    private func edge(_ shape: RoundedRectangle) -> some View {
        ZStack {
            shape.fill(tinted ? Color.accentColor : dark ? Color(white: 0.1) : Color(white: 0.8))
            if tinted { shape.fill(Color.black.opacity(dark ? 0.45 : 0.3)) }
        }
    }

    private var rim: [Color] {
        if tinted { return [.white.opacity(0.35), .black.opacity(0.1)] }
        return dark ? [.white.opacity(0.16), .white.opacity(0.03)] : [.black.opacity(0.06), .black.opacity(0.14)]
    }

    private var ink: Color {
        if tinted { return .white }
        if highlighted { return .accentColor }
        return dark ? Color(white: 0.94) : Color(white: 0.13)
    }

    private var shadow: Color { tinted ? Color.accentColor.opacity(dark ? 0.4 : 0.3) : .black.opacity(dark ? 0.35 : 0.08) }
}

/// The magic key's symbols as VoiceOver says them, and how far each is moved to look centered on a key.
enum MagicKeyNames {
    static func spoken(_ symbol: String) -> String {
        switch symbol {
        case "#": return tr("井号", "number sign")
        case "%": return tr("百分号", "percent sign")
        case "&": return tr("和号", "ampersand")
        case "*": return tr("星号", "asterisk")
        case "+": return tr("加号", "plus sign")
        case "@": return tr("at 符号", "at sign")
        case "|": return tr("竖线", "vertical bar")
        case "~": return tr("波浪号", "tilde")
        default: return symbol
        }
    }

    /// A fraction of the key's size, down: the font sets * high and the others a little above the middle.
    static func nudge(_ symbol: String) -> CGFloat {
        switch symbol {
        case "*": return 0.06
        default: return 0
        }
    }

    /// How much larger than the others it is drawn: the font's ~ and * are small marks beside # or @.
    static func scale(_ symbol: String) -> CGFloat {
        switch symbol {
        case "~": return 1.4
        case "*": return 1.2
        default: return 1
        }
    }
}
