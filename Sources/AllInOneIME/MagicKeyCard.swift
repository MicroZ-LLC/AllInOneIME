import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct MagicKeyCard: View {
    @ObservedObject var model: SettingsModel
    @StateObject private var dialog: MagicKeyDialog
    @ObservedObject private var status = MagicChordStatus.shared
    @State private var open = false

    init(model: SettingsModel) {
        self.model = model
        _dialog = StateObject(wrappedValue: MagicKeyDialog(settings: model))
    }

    private var trigger: String { model.config.commandTrigger }
    private var chord: KeyShortcut? { model.config.magicChord }

    var body: some View {
        Section {
            card
                .padding(.vertical, 6)
                .popover(isPresented: $open, arrowEdge: .bottom) { MagicKeyPopover(dialog: dialog) }
                .settingsRow(.magicKey, shown: model.spot)
        }
        .disabled(!model.canSave)
        .onAppear { status.recheck(model: model) }
        .onChange(of: model.canSave) { _, canSave in
            if !canSave { open = false }
        }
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
        Binding(get: { dialog.confirming != nil }, set: { if !$0 { dialog.confirming = nil } })
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 16) {
                bigKey
                summary
            }
        }
    }

    private var bigKey: some View {
        Button { open.toggle() } label: {
            Group {
                if let chord { MagicKeyCaps(chord: chord, height: 52) } else { KeyCap(symbol: trigger, size: 60, alone: 1) }
            }
            .keyboardFrame(padding: 7, keySize: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("魔法键", "Magic key"))
        .accessibilityValue(chord.map { MagicChord.name($0, language: UIText.language) } ?? MagicKeyNames.spoken(trigger))
        .accessibilityHint(tr("打开它能换成的键", "Shows the keys it can be"))
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(SettingsSpot.magicKey.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                    .accessibilityHidden(true)
                Button(open ? tr("取消", "Cancel") : tr("更换", "Change")) { open.toggle() }
                    .buttonStyle(.link).font(.callout)
                    .transaction { $0.animation = nil }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(MagicKeyText.cardNote(chord: chord, language: UIText.language)).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                effect
                warning
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var effect: some View {
        HStack(alignment: .center, spacing: 5) {
            hintKeys
            Image(systemName: "arrow.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(tr("命令面板", "command panel")).foregroundStyle(.secondary)
            Text("·").foregroundStyle(.tertiary).padding(.horizontal, 2).accessibilityHidden(true)
            Text(tr("例如 ", "e.g. ")).foregroundStyle(.secondary)
            if let chord {
                MagicKeyCaps(chord: chord, height: 22)
                Text("translate").monospaced().foregroundStyle(.primary)
            } else {
                Text(trigger + "translate").monospaced().foregroundStyle(.primary)
            }
        }
        .font(.callout)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    @ViewBuilder private var hintKeys: some View {
        if let chord { MagicKeyCaps(chord: chord, height: 22) } else { KeyCap(symbol: trigger, size: 22, alone: 1) }
    }

    @ViewBuilder private var warning: some View {
        if let chord, case let .taken(takers)? = status.check {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text(MagicKeyText.cardWarning(chord: chord, takers: takers, trigger: model.config.commandTriggerOn ? trigger : nil,
                                              language: UIText.language))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
    }
}

struct MagicKeyCaps: View {
    let chord: KeyShortcut
    let height: CGFloat

    var body: some View {
        HStack(spacing: max(2, height * 8 / 52)) {
            ForEach(Array(legends.enumerated()), id: \.offset) { _, key in
                KeyCap(symbol: key, size: height, alone: 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MagicChord.name(chord, language: UIText.language))
    }

    private var legends: [String] {
        let keys = MagicChord.keys(chord, language: UIText.language)
        guard chord.usage == 0x2C, let word = keys.last else { return keys }
        return Array(keys.dropLast()) + [KeyCap.spaceLegend(word, keySize: height)]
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
