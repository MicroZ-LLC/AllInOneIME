import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct MagicKeyCard: View {
    @ObservedObject var model: SettingsModel
    @StateObject private var dialog: MagicKeyDialog
    @ObservedObject private var status = MagicChordStatus.shared
    @State private var open = false
    @State private var ownShow = MagicKeyShow()
    @Environment(\.magicKeyShow) private var pageShow

    init(model: SettingsModel) {
        self.model = model
        _dialog = StateObject(wrappedValue: MagicKeyDialog(settings: model))
    }

    private var show: MagicKeyShow { pageShow ?? ownShow }
    private var trigger: String { model.config.commandTrigger }
    private var chord: KeyShortcut? { model.config.magicChord }
    private var face: MagicKeyFace { MagicKeyFace(chord: chord, trigger: chord == nil ? trigger : "") }

    var body: some View {
        card
            .padding(.horizontal, 24).padding(.vertical, 20)
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .blockGround(lit: true)
            .popover(isPresented: $open, arrowEdge: .bottom) { MagicKeyPopover(dialog: dialog) }
            .settingsRow(.magicKey, shown: model.spot)
        .disabled(!model.canSave)
        .onAppear { status.recheck(model: model) }
        .onChange(of: model.canSave) { _, canSave in
            if !canSave { open = false }
        }
        .onChange(of: face) { old, new in
            show.play(from: old, to: new)
        }
        .onDisappear { show.stop() }
        .onChange(of: open) { _, isOpen in
            if !isOpen { dialog.stopListening() }
        }
        .onChange(of: dialog.finished) { _, finished in
            guard finished else { return }
            dialog.finished = false
            open = false
        }
        .confirmationDialog(confirmTitle, isPresented: confirming, titleVisibility: .visible, presenting: dialog.confirming) { asked in
            Button(MagicKeyPopoverText.turnOff) { dialog.turnOff(asked) }
            Button(tr("取消", "Cancel"), role: .cancel) {}
        } message: { asked in
            Text(MagicKeyPopoverText.confirmMessage(chord: MagicChord.name(asked.chord, language: UIText.language),
                                                    names: asked.names.joined(separator: ", ")))
        }
    }

    private var confirmTitle: String {
        dialog.confirming.map {
            MagicKeyPopoverText.confirmTitle(chord: MagicChord.name($0.chord, language: UIText.language),
                                             names: $0.names.joined(separator: ", "))
        } ?? ""
    }

    private var confirming: Binding<Bool> {
        Binding(get: { dialog.confirming != nil }, set: { asking in
            guard !asking else { return }
            dialog.confirming = nil
            if !open { dialog.stopListening() }
        })
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: MagicKeyLayout.cardGap + 4) {
                bigKey.fixedSize().background { MagicKeyBeam(keySize: MagicKeyLayout.cardKeyHeight) }
                MagicKeyWords(show: show) { summary }
            }
            if let chord, case let .taken(takers)? = status.check { taken(chord, takers) }
        }
        .magicKeyRowLight(show)
    }

    private var bigKey: some View {
        Button { show.play(face) } label: {
            MagicKeySpot(show: show) {
                ZStack {
                    if let chord {
                        MagicKeyCaps(chord: chord, height: MagicKeyLayout.cardKeyHeight)
                    } else {
                        KeyCap(symbol: trigger, size: MagicKeyLayout.cardKeyHeight, alone: 1)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("魔法键", "Magic key"))
        .accessibilityValue(chord.map { MagicChord.spokenName($0, language: UIText.language) } ?? MagicKeyNames.spoken(trigger))
        .accessibilityHint(tr("打开它能换成的键", "Shows the keys it can be"))
        .accessibilityAction { open.toggle() }
    }

    private var summary: some View {
        HStack(spacing: 4) {
            Text(SettingsSpot.magicKey.title).font(.system(size: 22, weight: .semibold)).lineLimit(1)
            if let help = SettingsSpot.magicKey.help { HelpMark(help: help) }
            Spacer(minLength: 8)
            Button(open ? tr("取消", "Cancel") : tr("更换", "Change")) { open.toggle() }
                .controlSize(.large).fixedSize()
                .transaction { $0.animation = nil }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static let calloutSize = NSFont.preferredFont(forTextStyle: .callout).pointSize

    private func taken(_ chord: KeyShortcut, _ takers: [MagicChordTaker]) -> some View {
        let language = UIText.language, size = Self.calloutSize
        let line = ChordInlineText.fitting(MagicChordTaker.primary(takers)?.name ?? "", width: MagicKeyLayout.cardLineWidth, fontSize: size) {
            MagicKeyText.cardTakenOff(chord: chord, takers: MagicChordTaker.renamingPrimary(of: takers, to: $0), language: language)
        }
        let spoken = MagicKeyText.cardTakenOff(chord: chord, takers: takers, language: language)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.magicKey(MagicKeyPalette.warning)).accessibilityHidden(true)
            ChordInlineText.text(line, fontSize: size).foregroundStyle(.primary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel(ChordInlineText.spoken(spoken, language: language))
    }
}

struct MagicKeyBeam: View {
    let keySize: CGFloat
    @Environment(\.colorScheme) private var scheme

    private static let radius: CGFloat = 320

    var body: some View {
        let dark = scheme == .dark
        let near = dark ? Color(PanelLight.RGB(hex: 0xCDC6FF)).opacity(0.55) : Color(PanelLight.RGB(hex: 0x9688FF)).opacity(0.45)
        let middle = Color(PanelLight.RGB(hex: 0xAAA0FA)).opacity(dark ? 0.25 : 0.18)
        RadialGradient(stops: [.init(color: near, location: 0), .init(color: middle, location: dark ? 0.35 : 0.45), .init(color: .clear, location: 1)],
                       center: .center, startRadius: 0, endRadius: Self.radius)
            .frame(width: 2 * Self.radius, height: 2 * Self.radius)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct MagicKeyCaps: View {
    let chord: KeyShortcut
    let height: CGFloat

    var body: some View {
        let keys = MagicChord.keys(chord, language: UIText.language)
        HStack(spacing: MagicKeyLayout.keyGap(height: height)) {
            ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                let isSpace = chord.usage == 0x2C && index == keys.count - 1
                KeyCap(symbol: key, size: height, width: MagicKeyLayout.keyWidth(height: height, isSpace: isSpace), alone: 1)
                    .environment(\.keyIndex, index)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MagicChord.spokenName(chord, language: UIText.language))
    }
}

extension MagicKeyCard {
    static func showForImages(_ words: String, in model: SettingsModel) {
        for word in words.split(separator: ",").map(String.init) {
            if word.hasPrefix("key:"), Config.validCommandTrigger(String(word.dropFirst(4))) {
                model.config.commandTrigger = String(word.dropFirst(4))
            }
            if word.hasPrefix("chord:") { model.config.magicChord = imageChord(String(word.dropFirst(6))) }
        }
    }

    private static func imageChord(_ text: String) -> KeyShortcut? {
        let parts = text.split(separator: "-").map(String.init)
        guard parts.count == 2, let code = UInt16(parts[0]) else { return nil }
        let modifier: Modifiers
        switch parts[1] {
        case "shift": modifier = .shift
        case "control": modifier = .control
        case "command": modifier = .command
        default: modifier = .option
        }
        return MagicChord.recorded(keyCode: code, usage: MacKeyCodes.usage(code), modifiers: modifier, characters: "")
    }
}
