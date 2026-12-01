import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

/// The Mac keyboard's number row (`MagicKeyPicker.row`), one Mac key each (`KeyCap`) in one strip of a keyboard's
/// aluminium frame, the default (@) marked "default" under the strip: what the magic key card shows under the key in use
/// while it is open (`MagicKeyCard`). The keys are as large as the card's width lets the thirteen be, up to 40 pt
/// (`MagicKeyPicker.keySize`). The one in use is ringed and printed in the accent color, held down; ( ) and _, which the
/// magic key can't be, are dimmed and can't be clicked or reached with the keyboard. A click chooses a key: it presses
/// down, turns into the magic key (`KeyCap.alone`), then lifts off (`lifted`) to fly up into the magic key's place as the
/// card closes the row. With the keyboard focus on the row, ← and → move between the keys it can be, Space or Return
/// chooses one, Esc closes the row (the card's). VoiceOver reads the row as a radio group, "Magic key", each key a radio
/// button named in words ("tilde"), the chosen one selected, the dimmed ones "not available"; a magic key the row doesn't
/// offer (|, from an older version) is one more button after them, selected, named as the big key names it.
struct MagicKeyRow: View {
    let trigger: String
    /// The key chosen, while it turns into the magic key (`MagicKeyPicker.choosing`), and how far it has (0 to 1).
    let choosing: String?
    let turned: CGFloat
    /// The key chosen once it has lifted off, flying up into the magic key's place (`KeyFlight`): gone from the row.
    let lifted: String?
    let focus: FocusState<MagicKeyFocus?>.Binding
    /// Opened from the keyboard: the keyboard focus drawn on a key from the start, not only once ← or → is pressed.
    let fromKeyboard: Bool
    /// How wide the row can be: the card's width (`MagicKeyPicker.keySize`).
    let width: CGFloat
    let choose: (String) -> Void
    /// The key ← and → are on while the row has the keyboard focus.
    @State private var cursor = 0
    /// ← or → pressed: the keyboard focus drawn (a click doesn't ring a key).
    @State private var keyboard = false

    /// The settings' images: the keyboard focus drawn on this key, as when picking with the keyboard (`magickey=picking`).
    static var shownCursor: String?

    private let keys = MagicKeyPicker.row

    var body: some View {
        let size = MagicKeyPicker.keySize(forWidth: width), gap = MagicKeyPicker.gap(forKeySize: size)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: gap) {
                ForEach(Array(keys.enumerated()), id: \.element.symbol) { index, key in
                    Button { choose(key.symbol) } label: { Text(key.symbol) }
                        .buttonStyle(MagicKeyButtonStyle(symbol: key.symbol, size: size,
                                                         chosen: key.symbol == (choosing ?? trigger),
                                                         alone: key.symbol == choosing ? turned : 0, ringed: ringed(index)))
                        .disabled(!MagicKeyPicker.canChoose(key.symbol))
                        .focusable(false)
                        // Where the key chosen flies up from (`MagicKeyCard`).
                        .magicKeyFrame(key.symbol)
                        .opacity(key.symbol == lifted ? 0 : 1)
                }
            }
            .keyboardFrame(padding: gap, keySize: size)
            // Under the strip, each under its key: only the default's is written. As wide as its key whatever its
            // length, so the words stay under their keys.
            HStack(spacing: gap) {
                ForEach(keys, id: \.symbol) { key in
                    Text(key.symbol == Self.defaultSymbol ? tr("默认", "default") : " ")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary).fixedSize()
                        .frame(width: size)
                }
            }
            .padding(.horizontal, gap)
        }
        // Focused when it opens, from the keyboard or a click, so that Esc, ← → and Space reach it at once; the focus
        // drawn only once the keyboard is used.
        .focusable(interactions: .edit)
        .focused(focus, equals: .row)
        .focusEffectDisabled()
        // On the key in use; on @ when it is one the row doesn't offer (|, from an older version).
        .onAppear { cursor = keys.firstIndex { $0.symbol == trigger } ?? Self.defaultIndex }
        .onKeyPress(.leftArrow) { move(-1) }
        .onKeyPress(.rightArrow) { move(1) }
        // Repeats taken too, but only a key going down chooses: Space or Return held on the big key opens the row, and
        // its repeats, which then come here, mustn't choose the key under the cursor (with | in use, @) in its place.
        .onKeyPress(.space, phases: [.down, .repeat]) { chooseCursor($0) }
        .onKeyPress(.return, phases: [.down, .repeat]) { chooseCursor($0) }
        .accessibilityRepresentation {
            // Every button tagged with its symbol, the selection always one of them (`choices`).
            Picker(tr("魔法键", "Magic key"), selection: Binding(get: { selected }, set: choose)) {
                ForEach(Self.choices(selected: selected), id: \.self) { symbol in
                    Text(Self.spoken(symbol)).tag(symbol)
                        .disabled(Self.dimmed(symbol))
                }
            }
            .pickerStyle(.radioGroup)
        }
    }

    /// The key shown in use: the one being chosen, else the magic key.
    private var selected: String { choosing ?? trigger }

    private static let defaultSymbol = Config.default.commandTrigger
    private static let defaultIndex = MagicKeyPicker.row.firstIndex { $0.symbol == defaultSymbol } ?? 0

    /// The radio group's buttons for VoiceOver: the row's keys, and after them the key in use when the row doesn't have
    /// it (|, from an older version, which a config file keeps), so that the group's selection is never one it has no
    /// button for. Choosing it again changes nothing (`MagicKeyPicker.choose`).
    private static func choices(selected: String) -> [String] {
        let row = MagicKeyPicker.row.map(\.symbol)
        return row.contains(selected) ? row : row + [selected]
    }

    /// A key of the row the magic key can't be: ( ) and _, dimmed.
    private static func dimmed(_ symbol: String) -> Bool {
        !MagicKeyPicker.canChoose(symbol) && MagicKeyPicker.row.contains { $0.symbol == symbol }
    }

    /// As VoiceOver reads a key of the row: its symbol in words, "(default)" after @, "(not available)" after one the
    /// magic key can't be.
    private static func spoken(_ symbol: String) -> String {
        let name = MagicKeyNames.spoken(symbol)
        if dimmed(symbol) { return name + tr("（不可用）", " (not available)") }
        return symbol == defaultSymbol ? name + tr("（默认）", " (default)") : name
    }

    private func ringed(_ index: Int) -> Bool {
        if let shown = Self.shownCursor { return keys[index].symbol == shown }
        // Not while a key turns into the magic key: the choice is made, the row about to close.
        return (fromKeyboard || keyboard) && choosing == nil && focus.wrappedValue == .row && cursor == index
    }

    /// ← or →: to the next key that way the magic key can be, over the dimmed ones; at the end of the row, stays.
    private func move(_ step: Int) -> KeyPress.Result {
        keyboard = true
        var next = cursor + step
        while keys.indices.contains(next), !MagicKeyPicker.canChoose(keys[next].symbol) { next += step }
        if keys.indices.contains(next) { cursor = next }
        return .handled
    }

    /// Space or Return: the key under the cursor chosen as the key goes down, never by a repeat.
    private func chooseCursor(_ press: KeyPress) -> KeyPress.Result {
        if press.phase == .down { choose(keys[cursor].symbol) }
        return .handled
    }
}

/// Where the keyboard focus is on the magic key card: the big key, or the row of keys under it.
enum MagicKeyFocus: Hashable {
    case key, row
}

/// A key of the row: ringed in the accent color and held down when it is the one in use; its face lighter under the
/// pointer; pressed down while clicked; ringed where the keyboard focus is; `alone` of the way to the magic key.
private struct MagicKeyButtonStyle: ButtonStyle {
    let symbol: String
    let size: CGFloat
    let chosen: Bool
    let alone: CGFloat
    let ringed: Bool

    func makeBody(configuration: Configuration) -> some View {
        MagicKeyButton(symbol: symbol, size: size, chosen: chosen, alone: alone, ringed: ringed, pressed: configuration.isPressed)
    }
}

/// A key of the row; disabled (one the magic key can't be, or the whole card), its legends faded and the pointer not
/// lightening it.
private struct MagicKeyButton: View {
    let symbol: String
    let size: CGFloat
    let chosen: Bool
    let alone: CGFloat
    let ringed: Bool
    let pressed: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        KeyCap(symbol: symbol, size: size, alone: alone, pressed: pressed, hovering: hovering && enabled, chosen: chosen,
               dimmed: !enabled)
            .overlay {
                if ringed { KeyFocusRing(keySize: size).offset(y: chosen ? KeyCap.chosenDepth : 0) }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.08), value: hovering)
            .animation(.spring(response: 0.14, dampingFraction: 0.6), value: pressed)
            .animation(.spring(response: 0.16, dampingFraction: 0.62), value: chosen)
    }
}

/// The keyboard focus's ring around a key (`KeyCap` of `keySize`), as macOS draws it around a control.
struct KeyFocusRing: View {
    let keySize: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: keySize * 0.1 + 4, style: .continuous)
            .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3).padding(-4)
    }
}

/// The magic key's symbols: as VoiceOver says them, as their key is printed, and how large each is drawn on it.
enum MagicKeyNames {
    static func spoken(_ symbol: String) -> String {
        switch symbol {
        case "~": return tr("波浪号", "tilde")
        case "!": return tr("感叹号", "exclamation mark")
        case "@": return tr("at 符号", "at sign")
        case "#": return tr("井号", "number sign")
        case "$": return tr("美元符号", "dollar sign")
        case "%": return tr("百分号", "percent sign")
        case "^": return tr("脱字符", "caret")
        case "&": return tr("和号", "ampersand")
        case "*": return tr("星号", "asterisk")
        case "(": return tr("左括号", "left parenthesis")
        case ")": return tr("右括号", "right parenthesis")
        case "_": return tr("下划线", "underscore")
        case "+": return tr("加号", "plus sign")
        case "|": return tr("竖线", "vertical bar")
        default: return symbol
        }
    }

    /// The key's two legends as a U.S. Mac keyboard prints them: the symbol (typed with Shift) on top, the key's own
    /// under it (`MagicKeyPicker.row`; | over \, which a config file may still have).
    static func legends(_ symbol: String) -> (top: String, bottom: String) {
        if symbol == "|" { return ("|", "\\") }
        return (symbol, MagicKeyPicker.row.first { $0.symbol == symbol }?.base ?? "")
    }

    /// How much larger than the others it is drawn. Printed on a key (the owner's design): ~ and `, small marks, larger
    /// (20 pt and 15 pt where the others are 15 and 12), and the font's *, a small mark beside # or 2, which would be a
    /// dot on a small key. Alone on a key (`alone`), to look as large as the others: ~ and * larger, the font's | taller
    /// and @ wider ones smaller.
    static func scale(_ legend: String, alone: Bool = false) -> CGFloat {
        guard alone else {
            switch legend {
            case "~": return 20 / 15
            case "`": return 15 / 12
            case "*": return 1.25
            default: return 1
            }
        }
        switch legend {
        case "~": return 1.35
        case "*": return 1.25
        case "|", "\\": return 0.88
        case "@": return 0.95
        default: return 1
        }
    }

    /// Set where the font sets it on its line, not centered on what it draws (`KeyLegend`): the grave, a mark at the top
    /// of the line, sits high under the ~, and the underscore low over the -, as on the keys.
    static func onLine(_ legend: String) -> Bool { legend == "`" || legend == "_" }
}
