import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct MagicKeyRow: View {
    let trigger: String
    let choosing: String?
    let turned: CGFloat
    let lifted: String?
    let focus: FocusState<MagicKeyFocus?>.Binding
    let fromKeyboard: Bool
    let width: CGFloat
    let choose: (String) -> Void
    @State private var cursor = 0
    @State private var keyboard = false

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
                        .magicKeyFrame(key.symbol)
                        .opacity(key.symbol == lifted ? 0 : 1)
                }
            }
            .keyboardFrame(padding: gap, keySize: size)
            HStack(spacing: gap) {
                ForEach(keys, id: \.symbol) { key in
                    Text(key.symbol == Self.defaultSymbol ? tr("默认", "default") : " ")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary).fixedSize()
                        .frame(width: size)
                }
            }
            .padding(.horizontal, gap)
        }
        .focusable(interactions: .edit)
        .focused(focus, equals: .row)
        .focusEffectDisabled()
        .onAppear { cursor = keys.firstIndex { $0.symbol == trigger } ?? Self.defaultIndex }
        .onKeyPress(.leftArrow) { move(-1) }
        .onKeyPress(.rightArrow) { move(1) }
        .onKeyPress(.space, phases: [.down, .repeat]) { chooseCursor($0) }
        .onKeyPress(.return, phases: [.down, .repeat]) { chooseCursor($0) }
        .accessibilityRepresentation {
            Picker(tr("魔法键", "Magic key"), selection: Binding(get: { selected }, set: choose)) {
                ForEach(Self.choices(selected: selected), id: \.self) { symbol in
                    Text(Self.spoken(symbol)).tag(symbol)
                        .disabled(Self.dimmed(symbol))
                }
            }
            .pickerStyle(.radioGroup)
        }
    }

    private var selected: String { choosing ?? trigger }

    private static let defaultSymbol = Config.default.commandTrigger
    private static let defaultIndex = MagicKeyPicker.row.firstIndex { $0.symbol == defaultSymbol } ?? 0

    private static func choices(selected: String) -> [String] {
        let row = MagicKeyPicker.row.map(\.symbol)
        return row.contains(selected) ? row : row + [selected]
    }

    private static func dimmed(_ symbol: String) -> Bool {
        !MagicKeyPicker.canChoose(symbol) && MagicKeyPicker.row.contains { $0.symbol == symbol }
    }

    private static func spoken(_ symbol: String) -> String {
        let name = MagicKeyNames.spoken(symbol)
        if dimmed(symbol) { return name + tr("（不可用）", " (not available)") }
        return symbol == defaultSymbol ? name + tr("（默认）", " (default)") : name
    }

    private func ringed(_ index: Int) -> Bool {
        if let shown = Self.shownCursor { return keys[index].symbol == shown }
        return (fromKeyboard || keyboard) && choosing == nil && focus.wrappedValue == .row && cursor == index
    }

    private func move(_ step: Int) -> KeyPress.Result {
        keyboard = true
        var next = cursor + step
        while keys.indices.contains(next), !MagicKeyPicker.canChoose(keys[next].symbol) { next += step }
        if keys.indices.contains(next) { cursor = next }
        return .handled
    }

    private func chooseCursor(_ press: KeyPress) -> KeyPress.Result {
        if press.phase == .down { choose(keys[cursor].symbol) }
        return .handled
    }
}

enum MagicKeyFocus: Hashable {
    case key, row
}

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

struct KeyFocusRing: View {
    let keySize: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: keySize * 0.1 + 4, style: .continuous)
            .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3).padding(-4)
    }
}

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

    static func legends(_ symbol: String) -> (top: String, bottom: String) {
        if symbol == "|" { return ("|", "\\") }
        return (symbol, MagicKeyPicker.row.first { $0.symbol == symbol }?.base ?? "")
    }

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

    static func onLine(_ legend: String) -> Bool { legend == "`" || legend == "_" }
}
