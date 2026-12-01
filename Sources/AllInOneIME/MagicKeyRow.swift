import AllInOneIMECore
import SwiftUI

/// The symbols the magic key can be (`Config.commandTriggers`), one Mac key each (`KeyCap`) in one strip of a keyboard's
/// aluminium frame as a row of a keyboard, the one in use in the accent color, the default (@) marked "default"
/// under the strip. A click chooses a key, pressing it. With the keyboard focus on the row, ← and → move between the
/// keys and Space or Return chooses one. VoiceOver reads the row as a radio group, "Magic key", each key a radio button
/// named in words ("tilde"), the chosen one selected.
struct MagicKeyRow: View {
    @Binding var trigger: String
    @FocusState private var focused: Bool
    /// The key ← and → are on while the row has the keyboard focus.
    @State private var cursor = 0

    /// The settings' images: the keyboard focus drawn on this key, as when picking with the keyboard (`magickey=picking`).
    static var shownCursor: String?

    private let symbols = Config.commandTriggers

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Self.gap) {
                ForEach(Array(symbols.enumerated()), id: \.element) { index, symbol in
                    Button { choose(symbol) } label: { Text(symbol) }
                        .buttonStyle(MagicKeyButtonStyle(symbol: symbol, chosen: symbol == trigger,
                                                         ringed: ringed(index)))
                        .focusable(false)
                }
            }
            .keyboardFrame(padding: Self.framePadding, keySize: Self.keySize)
            // Under the strip, each under its key: only the default's is written. As wide as its key whatever its
            // length, so the words stay under their keys.
            HStack(spacing: Self.gap) {
                ForEach(symbols, id: \.self) { symbol in
                    Text(symbol == Self.defaultSymbol ? tr("默认", "default") : " ")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary).fixedSize()
                        .frame(width: Self.keySize)
                }
            }
            .padding(.horizontal, Self.framePadding)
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
    /// Between two keys, and the frame around them, as on a Mac keyboard: about 17 % of a key.
    static let gap: CGFloat = 5.5
    static let framePadding: CGFloat = 5.5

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

/// A key of the row: in the accent color when it is the one in use; its face lighter under the pointer;
/// pressed down while clicked; ringed where the keyboard focus is.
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
        let size = MagicKeyRow.keySize
        KeyCap(symbol: symbol, size: size, pressed: pressed, hovering: hovering && enabled, chosen: chosen)
            .overlay {
                if ringed {
                    RoundedRectangle(cornerRadius: size * 0.1 + 4, style: .continuous)
                        .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3).padding(-4)
                }
            }
            .opacity(enabled ? 1 : 0.5)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.08), value: hovering)
            .animation(.spring(response: 0.14, dampingFraction: 0.6), value: pressed)
            .animation(.easeOut(duration: 0.12), value: chosen)
    }
}

/// The magic key's symbols: as VoiceOver says them, as their key is printed, and how large each is drawn on it.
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

    /// The key's two legends as a U.S. Mac keyboard prints them: the symbol (typed with Shift) on top, the key's own
    /// under it.
    static func legends(_ symbol: String) -> (top: String, bottom: String) {
        switch symbol {
        case "~": return ("~", "`")
        case "@": return ("@", "2")
        case "#": return ("#", "3")
        case "%": return ("%", "5")
        case "&": return ("&", "7")
        case "*": return ("*", "8")
        case "+": return ("+", "=")
        case "|": return ("|", "\\")
        default: return (symbol, "")
        }
    }

    /// How much larger than the others it is drawn, to look as large: the font's * is a small mark beside # or 2, its |
    /// and \ tall ones. ~ and ` stay small, as the key prints them, but ~ alone on a key (`alone`) is drawn larger.
    static func scale(_ legend: String, alone: Bool = false) -> CGFloat {
        switch legend {
        case "~": return alone ? 1.35 : 1
        case "`": return 1.1
        case "*": return 1.25
        case "|", "\\": return 0.88
        case "@": return 0.95
        default: return 1
        }
    }

    /// Set where the font sets it on its line, not centered on what it draws (`KeyLegend`): the grave, a mark at the top
    /// of the line, sits high under the ~, as on the key.
    static func onLine(_ legend: String) -> Bool { legend == "`" }
}
