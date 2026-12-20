import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct MagicKeyPopover: View {
    @ObservedObject var dialog: MagicKeyDialog
    @ObservedObject private var settings: SettingsModel

    init(dialog: MagicKeyDialog) {
        self.dialog = dialog
        settings = dialog.settings
    }

    private var trigger: String { settings.config.commandTrigger }
    private var characterOn: Bool { settings.config.commandTriggerOn }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            caption(MagicKeyPopoverText.character)
            HStack(spacing: 10) {
                tile
                if settings.config.magicChord != nil { noneChoice }
                Spacer(minLength: 0)
            }
            refusedCharacter
            caption(MagicKeyPopoverText.combination).padding(.top, 2)
            HStack(spacing: 10) {
                MagicChordRecorderField(dialog: dialog, settings: settings)
                chip
            }
            result
            Text(MagicKeyPopoverText.footer).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 380)
        .background(Color.clear.contentShape(Rectangle()).onTapGesture { dialog.cancelEitherRecording() })
        .onDisappear { dialog.stopListening() }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).textCase(.uppercase)
    }

    private var tile: some View {
        let recording = dialog.stage == .recordingCharacter
        let note = recording ? MagicKeyPopoverText.pressCharacter
            : characterOn ? MagicKeyPopoverText.atLineStart : MagicKeyPopoverText.none
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button { dialog.startRecordingCharacter() } label: {
            VStack(spacing: 6) {
                KeyCap(symbol: trigger, size: 34, alone: 1, dimmed: !characterOn)
                Text(note).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(shape.fill(characterOn ? Color.accentColor.opacity(0.15) : Color.clear))
            .overlay(shape.strokeBorder(recording || characterOn ? Color.accentColor : Color.secondary.opacity(0.4),
                                        lineWidth: recording ? 2 : characterOn ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(MagicKeyPopoverText.character)
        .accessibilityValue(characterOn ? MagicKeyNames.spoken(trigger) : MagicKeyPopoverText.none)
        .accessibilityHint(MagicKeyPopoverText.characterHint)
        .help(MagicKeyPopoverText.characterHint)
    }

    private var noneChoice: some View {
        let selected = !characterOn
        return Button { dialog.chooseNone() } label: {
            Text(MagicKeyPopoverText.noneChoice).font(.callout)
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background {
                    Capsule().fill(selected ? Color.accentColor : Color.secondary.opacity(0.4))
                        .overlay { Capsule().inset(by: selected ? 1.5 : 1).fill(Color(nsColor: .windowBackgroundColor)) }
                        .overlay { Capsule().inset(by: selected ? 1.5 : 1).fill(selected ? Color.accentColor.opacity(0.15) : Color.clear) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(MagicKeyPopoverText.noneHelp)
        .accessibilityHint(MagicKeyPopoverText.noneHelp)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var refusedCharacter: some View {
        if case let .characterRefused(message) = dialog.stage {
            VStack(alignment: .leading, spacing: 8) {
                Text(message).font(.callout).foregroundStyle(Color.red).fixedSize(horizontal: false, vertical: true)
                Button(MagicKeyPopoverText.tryAnother) { dialog.tryAnotherCharacter() }.buttonStyle(.bordered)
            }
        }
    }

    private var chip: some View {
        let keys = MagicChord.keys(MagicChord.recommended, language: UIText.language)
        return HStack(spacing: 5) {
            MagicKeyCaps(keys: keys, height: 20)
            Text(MagicKeyPopoverText.recommended).font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
        }
        .lineLimit(1)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background { Capsule().fill(Color.secondary.opacity(0.4)).overlay { Capsule().inset(by: 1).fill(Color(nsColor: .windowBackgroundColor)) } }
        .fixedSize()
        .onTapGesture { dialog.recordRecommended() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(MagicChord.name(MagicChord.recommended, language: UIText.language) + ", " + MagicKeyPopoverText.recommended)
        .accessibilityAction { dialog.recordRecommended() }
    }

    @ViewBuilder private var result: some View {
        if case let .verdict(verdict) = dialog.stage {
            VStack(alignment: .leading, spacing: 8) {
                Text(verdict.text).font(.callout).foregroundStyle(verdict.isProblem ? Color.red : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    ForEach(verdict.buttons, id: \.self) { button in
                        switch button {
                        case .tryAnother: Button(MagicKeyPopoverText.tryAnother) { dialog.tryAnother() }.buttonStyle(.bordered)
                        case .useAnyway: Button(MagicKeyPopoverText.useAnyway) { dialog.useAnyway() }.buttonStyle(.borderedProminent)
                        }
                    }
                    if let opens = verdict.opens { Button(opens.title) { opens.perform() }.buttonStyle(.bordered) }
                }
            }
        }
    }
}
