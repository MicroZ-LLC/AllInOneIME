import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct MagicKeyCard: View {
    @ObservedObject var model: SettingsModel
    @State private var picker = MagicKeyCard.shownPicker ?? MagicKeyPicker()
    @State private var turned = MagicKeyCard.shownTurned
    @State private var fromKeyboard = false
    @State private var before: String?
    @State private var frames: [String: CGRect] = [:]
    @State private var width: CGFloat = 0
    @State private var flyer: MagicKeyFlyer?
    @State private var flown: CGFloat = 0
    @FocusState private var focus: MagicKeyFocus?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static var shownPicker: MagicKeyPicker?
    static var shownTurned: CGFloat = 0

    static let space = "magic key card"
    static let bigKey = "magic key"

    private var trigger: String { model.config.commandTrigger }
    private var shown: String { before ?? trigger }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: Self.gap) {
                    bigKey
                    summary
                }
                if picker.isOpen {
                    MagicKeyRow(trigger: trigger, choosing: picker.choosing, turned: turned, lifted: flyer?.symbol,
                                focus: $focus, fromKeyboard: fromKeyboard, width: width, choose: choose)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -6)))
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .coordinateSpace(.named(Self.space))
            .onPreferenceChange(MagicKeyFrames.self) { frames = $0 }
            .overlay { KeyFlight(flyer: flyer, progress: flown) }
            .padding(.vertical, 6)
            .onKeyPress(.escape) { close() ? .handled : .ignored }
            .settingsRow(.magicKey, shown: model.spot)
        }
        .disabled(!model.canSave)
        .onChange(of: model.canSave) { _, canSave in
            if !canSave { shut() }
        }
    }

    private static let framePadding: CGFloat = 7
    private static let gap: CGFloat = 16
    private static let turning = Animation.easeInOut(duration: 0.15)
    private static let flying = Animation.easeInOut(duration: 0.2)
    private static let fading = Animation.easeInOut(duration: 0.2)

    private var bigKey: some View {
        Button { toggle(fromKeyboard: false) } label: { Text(shown) }
            .buttonStyle(MagicKeyCapStyle(symbol: shown, ringed: focus == .key))
            .focused($focus, equals: .key)
            .focusEffectDisabled()
            .onKeyPress(.space, phases: [.down, .repeat]) { pressBigKey($0) }
            .onKeyPress(.return, phases: [.down, .repeat]) { pressBigKey($0) }
            .magicKeyFrame(Self.bigKey)
            .keyboardFrame(padding: Self.framePadding, keySize: MagicKeyCap.size)
            .accessibilityLabel(tr("魔法键", "Magic key"))
            .accessibilityValue(MagicKeyNames.spoken(trigger))
            .accessibilityHint(picker.isOpen ? tr("收起下面的键，不做更改", "Closes the keys below, nothing changed")
                                             : tr("打开它能换成的键", "Shows the keys it can be"))
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(SettingsSpot.magicKey.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                    .accessibilityHidden(true)
                Button(picker.isOpen ? tr("取消", "Cancel") : tr("更换", "Change")) { toggle(fromKeyboard: false) }
                    .buttonStyle(.link).font(.callout)
                    .transaction { $0.animation = nil }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(SettingsSpot.magicKey.note ?? "").font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                effect
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var effect: some View {
        HStack(alignment: .center, spacing: 5) {
            KeyCap(symbol: shown, size: 20, alone: 1)
            Image(systemName: "arrow.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(tr("命令面板", "command panel")).foregroundStyle(.secondary)
            Text("·").foregroundStyle(.tertiary).padding(.horizontal, 2).accessibilityHidden(true)
            Text(tr("例如 ", "e.g. ")).foregroundStyle(.secondary)
                + Text(shown + "translate").monospaced().foregroundStyle(.primary)
        }
        .font(.callout)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private func pressBigKey(_ press: KeyPress) -> KeyPress.Result {
        if press.phase == .down { toggle(fromKeyboard: true) }
        return .handled
    }

    private func toggle(fromKeyboard keyboard: Bool) {
        guard picker.choosing == nil, before == nil else { return }
        if !picker.isOpen { (turned, fromKeyboard) = (0, keyboard) }
        withAnimation(reduceMotion ? Self.fading : .spring(response: 0.3, dampingFraction: 0.9)) {
            picker.toggle()
        }
        if picker.isOpen {
            focus = .row
            DispatchQueue.main.async {
                guard picker.isOpen, picker.choosing == nil, focus != .row else { return }
                log.notice("magic key: the row opened without the keyboard focus; focused again")
                focus = .row
            }
        } else if focus == .row {
            focus = .key
        }
    }

    private func close() -> Bool {
        var handled = false
        withAnimation(reduceMotion ? Self.fading : .spring(response: 0.3, dampingFraction: 0.9)) {
            handled = picker.close()
        }
        if handled, !picker.isOpen, focus == .row { focus = .key }
        return handled
    }

    private func choose(_ symbol: String) {
        guard picker.choose(symbol) else { return }
        guard !reduceMotion else {
            return withAnimation(Self.fading) {
                model.config.commandTrigger = symbol
                land()
            }
        }
        if symbol != trigger { (before, model.config.commandTrigger) = (trigger, symbol) }
        withAnimation(Self.turning) { turned = 1 } completion: { lift() }
    }

    private func lift() {
        guard let symbol = picker.choosing, before != nil, let from = frames[symbol], let to = frames[Self.bigKey] else {
            return withAnimation(Self.flying) { land() }
        }
        flyer = MagicKeyFlyer(symbol: symbol, from: from, to: to)
        DispatchQueue.main.async {
            withAnimation(Self.flying) {
                picker.finish()
                flown = 1
            } completion: {
                withTransaction(\.disablesAnimations, true) { land() }
            }
        }
    }

    private func land() {
        picker.finish()
        (before, flyer, flown) = (nil, nil, 0)
        if focus == .row { focus = .key }
    }

    private func shut() {
        withAnimation(reduceMotion ? Self.fading : .spring(response: 0.3, dampingFraction: 0.9)) {
            picker = MagicKeyPicker()
        }
        (turned, before, flyer, flown) = (0, nil, nil, 0)
        if focus == .row { focus = nil }
    }
}

extension MagicKeyCard {
    static func showForImages(_ words: String, in model: SettingsModel) {
        for word in words.split(separator: ",").map(String.init) {
            if word == "open" || word == "picking" { shownPicker = MagicKeyPicker(isOpen: true) }
            if word == "picking" { MagicKeyRow.shownCursor = "!" }
            if word.hasPrefix("key:"), Config.validCommandTrigger(String(word.dropFirst(4))) {
                model.config.commandTrigger = String(word.dropFirst(4))
            }
            if word.hasPrefix("effect:"), let way = Double(word.dropFirst(7)) {
                var picker = MagicKeyPicker(isOpen: true)
                _ = picker.choose(model.config.commandTrigger == "#" ? "%" : "#")
                (shownPicker, shownTurned) = (picker, CGFloat(way))
            }
        }
    }
}

private struct MagicKeyCapStyle: ButtonStyle {
    let symbol: String
    let ringed: Bool

    func makeBody(configuration: Configuration) -> some View {
        MagicKeyCap(symbol: symbol, ringed: ringed, pressed: configuration.isPressed)
    }
}

private struct MagicKeyCap: View {
    let symbol: String
    let ringed: Bool
    let pressed: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    static let size: CGFloat = 60

    var body: some View {
        KeyCap(symbol: symbol, size: Self.size, alone: 1, pressed: pressed, hovering: hovering && enabled)
        .overlay { if ringed { KeyFocusRing(keySize: Self.size) } }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.08), value: hovering)
        .animation(.spring(response: 0.14, dampingFraction: 0.6), value: pressed)
    }
}

private struct MagicKeyFlyer {
    let symbol: String
    let from: CGRect
    let to: CGRect
}

private struct KeyFlight: View, Animatable {
    let flyer: MagicKeyFlyer?
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        if let flyer {
            let way = min(max(progress, 0), 1)
            let size = flyer.from.width + (flyer.to.width - flyer.from.width) * way
            KeyCap(symbol: flyer.symbol, size: size, alone: 1)
                .position(x: flyer.from.midX + (flyer.to.midX - flyer.from.midX) * way,
                          y: flyer.from.midY + (flyer.to.midY - flyer.from.midY) * way)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

struct MagicKeyFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    func magicKeyFrame(_ name: String) -> some View {
        background(GeometryReader { geometry in
            Color.clear.preference(key: MagicKeyFrames.self,
                                   value: [name: geometry.frame(in: .named(MagicKeyCard.space))])
        })
    }
}
