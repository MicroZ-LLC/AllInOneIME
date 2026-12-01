import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

/// Common's magic key section, closed or open (`MagicKeyPicker`, owner 2026-11-30). Closed: the key in use drawn large
/// as a real Mac key with its symbol alone (`MagicKeyCap`), what it does and how a command is typed with it. A click on
/// the key or on Change, or Space or Return on it, opens under it, inline and as wide as the card, the Mac keyboard's
/// number row, the symbols it can be among its keys (`MagicKeyRow`), the keyboard focus on it; Esc, wherever the focus is
/// on the card, or the key or Cancel again, closes the row with nothing changed. A config file that can't be read
/// disables the card and closes the row. A click on a key of the row chooses it, saved at once: it presses down, its
/// base legend is wiped away as its symbol slides to the middle and grows, then it lifts off as the row closes and flies
/// up into the magic key's place, about 0.3 s in all (with Reduce Motion: a cross-fade). Still the config's
/// `commandTrigger`. For VoiceOver the big key is a button, "Magic key, tilde", and the row a radio group.
struct MagicKeyCard: View {
    @ObservedObject var model: SettingsModel
    @State private var picker = MagicKeyCard.shownPicker ?? MagicKeyPicker()
    /// How far the key being chosen has turned into the magic key (`KeyCap.alone`).
    @State private var turned = MagicKeyCard.shownTurned
    /// The row opened from the keyboard (Space or Return on the big key): the keyboard focus drawn on it at once.
    @State private var fromKeyboard = false
    /// While a new key turns and flies up: the one in use before it, which the big key shows until it lands.
    @State private var before: String?
    /// The keys' frames on the card (`MagicKeyFrames`), where a flight starts and ends.
    @State private var frames: [String: CGRect] = [:]
    /// The card's width inside: the row's (`MagicKeyPicker.keySize`).
    @State private var width: CGFloat = 0
    /// The key flying up, and how far it has (`KeyFlight`).
    @State private var flyer: MagicKeyFlyer?
    @State private var flown: CGFloat = 0
    @FocusState private var focus: MagicKeyFocus?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The settings' images (`magickey=…`, `SettingsPageImages`): the card open, and a key being chosen; nil, closed.
    static var shownPicker: MagicKeyPicker?
    /// …and how far that key has turned into the magic key.
    static var shownTurned: CGFloat = 0

    /// The card's coordinates, the keys' frames' (`magicKeyFrame`); the big key's name among them.
    static let space = "magic key card"
    static let bigKey = "magic key"

    private var trigger: String { model.config.commandTrigger }
    /// What the card shows as the key in use: the one saved, or the one before it while the new one flies up.
    private var shown: String { before ?? trigger }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: Self.gap) {
                    bigKey
                    summary
                }
                if picker.isOpen {
                    // As wide as the card, under the key and the words: the whole number row has to fit in the narrowest
                    // window (760 pt).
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
            // On the key, the row or Change: Esc is the card's while the row is open.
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
    /// The choice, about 0.3 s in all (owner, 2026-11-30): the row's key turning into the magic key (it pressed down as
    /// it was clicked), then flying up into the magic key's place as the row closes.
    private static let turning = Animation.easeInOut(duration: 0.15)
    private static let flying = Animation.easeInOut(duration: 0.2)
    private static let fading = Animation.easeInOut(duration: 0.2)

    /// The key in use, a button: it opens the row, or closes it with nothing changed.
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
                // The big key is named so for VoiceOver.
                Text(SettingsSpot.magicKey.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                    .accessibilityHidden(true)
                Button(picker.isOpen ? tr("取消", "Cancel") : tr("更换", "Change")) { toggle(fromKeyboard: false) }
                    .buttonStyle(.link).font(.callout)
                    // Its word swapped at once: animated, the other word's width cuts it short on the way.
                    .transaction { $0.animation = nil }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(SettingsSpot.magicKey.note ?? "").font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                effect
            }
            .accessibilityElement(children: .combine)
        }
        // In a narrow window the lines wrap only where they have to.
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What the key does, then a command as it is typed with it: "@ → command panel · e.g. @translate".
    private var effect: some View {
        HStack(alignment: .center, spacing: 5) {
            // Too small for two legends to be read: the symbol alone.
            KeyCap(symbol: shown, size: 20, alone: 1)
            // VoiceOver reads the words alone: "command panel, e.g. @translate".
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

    /// Space or Return on the big key: the row opens or closes as the key goes down, not again with each repeat of a key
    /// held; the repeats are taken all the same, so that none goes on to the button or the window.
    private func pressBigKey(_ press: KeyPress) -> KeyPress.Result {
        if press.phase == .down { toggle(fromKeyboard: true) }
        return .handled
    }

    /// The row opening (a key turned before starts as printed again) or closing, from the keyboard or a click: the
    /// keyboard focus goes with it. Not while a key is being chosen: the row is closing with it.
    private func toggle(fromKeyboard keyboard: Bool) {
        guard picker.choosing == nil, before == nil else { return }
        if !picker.isOpen { (turned, fromKeyboard) = (0, keyboard) }
        withAnimation(reduceMotion ? Self.fading : .spring(response: 0.3, dampingFraction: 0.9)) {
            picker.toggle()
        }
        // On the row either way, so that Esc, ← → and Space reach it; drawn only from the keyboard (`MagicKeyRow`).
        if picker.isOpen {
            focus = .row
            // Asked for again once the row is there: in the update that adds it, the focus may find no row yet.
            DispatchQueue.main.async {
                guard picker.isOpen, picker.choosing == nil, focus != .row else { return }
                log.notice("magic key: the row opened without the keyboard focus; focused again")
                focus = .row
            }
        } else if focus == .row {
            focus = .key
        }
    }

    /// Esc: the row closes with nothing changed, the keyboard focus back on the big key.
    private func close() -> Bool {
        var handled = false
        withAnimation(reduceMotion ? Self.fading : .spring(response: 0.3, dampingFraction: 0.9)) {
            handled = picker.close()
        }
        if handled, !picker.isOpen, focus == .row { focus = .key }
        return handled
    }

    /// A key of the row chosen: saved at once, shown on the big key once it has flown there (`before` till then). It is
    /// held down as the one in use and turns into the magic key, then lifts off; with Reduce Motion, a cross-fade.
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

    /// The key turned: it lifts off the row and flies up into the big key's place as the row closes, the row only once it
    /// has drawn without it (else the key would stay behind, fading out with the row). The key in use chosen again: the
    /// row just closes.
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
                // The key flown up already shows the symbol where the big key will: no legend rolling in under it.
                withTransaction(\.disablesAnimations, true) { land() }
            }
        }
    }

    /// The row closed, the big key showing the key in use, the keyboard focus back on it.
    private func land() {
        picker.finish()
        (before, flyer, flown) = (nil, nil, 0)
        if focus == .row { focus = .key }
    }

    /// The card disabled (its config file can't be read): the row closed and a key being chosen dropped, as it was
    /// before it opened; the focus left where the window puts it.
    private func shut() {
        withAnimation(reduceMotion ? Self.fading : .spring(response: 0.3, dampingFraction: 0.9)) {
            picker = MagicKeyPicker()
        }
        (turned, before, flyer, flown) = (0, nil, nil, 0)
        if focus == .row { focus = nil }
    }
}

extension MagicKeyCard {
    /// The settings' images, `magickey=` and any of, comma-separated: `open` (the row shown), `picking` (open, the
    /// keyboard focus on !), `effect:P` (open, # chosen, or % where # is in use, P of the way from 0 to 1 into the magic
    /// key), `key:S` (S shown as the key in use, not saved; | too, as a config file may have it).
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

/// The magic key drawn large as a key of a Mac keyboard (`KeyCap`) with its symbol alone, in its bit of the keyboard's
/// frame: a button that opens the row of keys it can be. Pressed down while clicked, its face lighter under the pointer,
/// ringed where the keyboard focus is. A new symbol rolls in as on any key (`KeyCap`; with Reduce Motion, fades in), but
/// for one flown up into its place (`KeyFlight`), there at once.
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

/// A key of the row chosen, flying from its frame there (`from`) to the big key's (`to`), on the card.
private struct MagicKeyFlyer {
    let symbol: String
    let from: CGRect
    let to: CGRect
}

/// The key flying up: drawn as the magic key draws it (its symbol alone), `progress` of the way from the row to the big
/// key's place, growing as it goes; over the card, not in the way of the pointer or VoiceOver. Nothing when no key flies.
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

/// The magic key card's keys' frames, by name (`MagicKeyCard.bigKey`, or a row key's symbol), in the card's coordinates.
struct MagicKeyFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Reports this key's frame on the magic key card, under `name` (`MagicKeyFrames`).
    func magicKeyFrame(_ name: String) -> some View {
        background(GeometryReader { geometry in
            Color.clear.preference(key: MagicKeyFrames.self,
                                   value: [name: geometry.frame(in: .named(MagicKeyCard.space))])
        })
    }
}
