import AllInOneIMECore
import AllInOneIMEMac
import AppKit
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
        Binding(get: { dialog.confirming != nil }, set: { asking in
            guard !asking else { return }
            dialog.confirming = nil
            if !open { dialog.stopListening() }
        })
    }

    private var card: some View {
        HStack(alignment: .top, spacing: 16) {
            bigKey.frame(width: MagicKeyLayout.cardKeyArea)
            summary
        }
    }

    private var bigKey: some View {
        Button { open.toggle() } label: {
            Group {
                if let chord {
                    MagicKeyCaps(chord: chord, height: MagicKeyLayout.cardKeyHeight)
                } else {
                    KeyCap(symbol: trigger, size: MagicKeyLayout.cardKeyHeight, alone: 1)
                }
            }
            .keyboardFrame(padding: 7, keySize: MagicKeyLayout.cardKeyHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("魔法键", "Magic key"))
        .accessibilityValue(chord.map { MagicChord.spokenName($0, language: UIText.language) } ?? MagicKeyNames.spoken(trigger))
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
                if let chord, case let .taken(takers)? = status.check {
                    taken(chord, takers)
                } else {
                    let line = MagicKeyText.cardLine(chord: chord, trigger: trigger, language: UIText.language)
                    ChordInlineText.text(line, fontSize: Self.calloutSize)
                        .font(.callout).foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(ChordInlineText.spoken(line, language: UIText.language))
                    if let chord { example(chord) }
                }
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.top, MagicKeyLayout.cardTextTop)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func example(_ chord: KeyShortcut) -> some View {
        HStack(alignment: .center, spacing: 5) {
            Text(MagicKeyText.cardExample(language: UIText.language)).foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
            MagicKeyCaps(chord: chord, height: MagicKeyLayout.cardExampleKeyHeight)
            Text("translate").monospaced().foregroundStyle(.primary)
            if model.config.commandTriggerOn {
                Text("·").foregroundStyle(.tertiary).padding(.horizontal, 2).accessibilityHidden(true)
                Text(MagicKeyText.cardAlsoCharacter(trigger: trigger, language: UIText.language))
                    .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
            }
        }
        .font(.callout)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    static let calloutSize = NSFont.preferredFont(forTextStyle: .callout).pointSize

    private func taken(_ chord: KeyShortcut, _ takers: [MagicChordTaker]) -> some View {
        let language = UIText.language, size = Self.calloutSize
        let characterOn = model.config.commandTriggerOn
        let name = MagicChordTaker.primary(takers)?.name ?? ""
        let next = MagicKeyText.cardTakenNext(trigger: trigger, language: language)
        let restText = MagicKeyText.sentences(["", next], language: language)
        let rest = ChordInlineText.text(restText, fontSize: size).foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
        let head: String
        if characterOn {
            head = ChordInlineText.fittingHead(name, before: restText, width: MagicKeyLayout.cardLineWidth, fontSize: size) {
                MagicKeyText.cardTaken(chord: chord, takers: MagicChordTaker.renamingPrimary(of: takers, to: $0), language: language)
            }
        } else {
            head = ChordInlineText.fitting(name, width: MagicKeyLayout.cardLineWidth, fontSize: size) {
                MagicKeyText.cardTakenOff(chord: chord, takers: MagicChordTaker.renamingPrimary(of: takers, to: $0), language: language)
            }
        }
        let primary = ChordInlineText.text(head, fontSize: size).foregroundStyle(.primary)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.magicKey(MagicKeyPalette.warning)).accessibilityHidden(true)
            characterOn ? primary + rest : primary
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel(ChordInlineText.spoken(spokenTaken(chord, takers, next: next, characterOn: characterOn), language: language))
    }

    private func spokenTaken(_ chord: KeyShortcut, _ takers: [MagicChordTaker], next: String, characterOn: Bool) -> String {
        let language = UIText.language
        guard characterOn else { return MagicKeyText.cardTakenOff(chord: chord, takers: takers, language: language) }
        return MagicKeyText.sentences([MagicKeyText.cardTaken(chord: chord, takers: takers, language: language), next], language: language)
    }
}

struct MagicKeyCaps: View {
    let chord: KeyShortcut
    let height: CGFloat

    var body: some View {
        let keys = MagicChord.keys(chord, language: UIText.language)
        HStack(spacing: max(2, height * 8 / 52)) {
            ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                let isSpace = chord.usage == 0x2C && index == keys.count - 1
                KeyCap(symbol: key, size: height, width: MagicKeyLayout.keyWidth(height: height, isSpace: isSpace), alone: 1)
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
