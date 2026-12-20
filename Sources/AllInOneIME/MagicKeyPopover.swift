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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            caption(MagicKeyPopoverText.character)
            HStack(spacing: 10) {
                ForEach(MagicKeyChoices.characters(current: trigger), id: \.self) { tile($0) }
                Spacer(minLength: 0)
            }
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
        .background(Color.clear.contentShape(Rectangle()).onTapGesture { dialog.cancelRecording() })
        .onDisappear { dialog.stopListening() }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).textCase(.uppercase)
    }

    private func tile(_ symbol: String) -> some View {
        let current = symbol == trigger
        return Button { dialog.choose(character: symbol) } label: {
            VStack(spacing: 6) {
                KeyCap(symbol: symbol, size: 34, alone: 1)
                Text(current ? MagicKeyPopoverText.current : MagicKeyPopoverText.afterSpace)
                    .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(current ? Color.accentColor.opacity(0.15) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(current ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: current ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(MagicKeyNames.spoken(symbol))
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private var chip: some View {
        let keys = MagicChord.keys(MagicChord.recommended, language: UIText.language)
        return HStack(spacing: 5) {
            KeyCap(symbol: keys[0], size: 18, alone: 1)
            Text(keys[1]).font(.callout)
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
