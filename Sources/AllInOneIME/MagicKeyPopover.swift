import AllInOneIMECore
import AllInOneIMEMac
import AppKit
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
            VStack(alignment: .leading, spacing: 10) {
                caption(MagicKeyPopoverText.character)
                characterRow
                characterSlot
                tryAnotherCharacter
            }
            .disabled(dialog.stage == .recording)
            .compositingGroup()
            .opacity(dialog.stage == .recording ? MagicKeyLayout.dimmedOpacity : 1)
            VStack(alignment: .leading, spacing: 10) {
                caption(MagicKeyPopoverText.combination).padding(.top, 2)
                HStack(spacing: 10) {
                    MagicChordRecorderField(dialog: dialog, settings: settings)
                    if dialog.suggestion != nil { chip }
                }
                combinationSlot
                detailSlot
                verdictButtons
            }
            .disabled(dialog.stage == .recordingCharacter)
            .compositingGroup()
            .opacity(dialog.stage == .recordingCharacter ? MagicKeyLayout.dimmedOpacity : 1)
        }
        .padding([.top, .horizontal], MagicKeyLayout.popoverPadding)
        .padding(.bottom, MagicKeyLayout.popoverBottomPadding)
        .frame(width: MagicKeyLayout.popoverWidth)
        .background(Color.clear.contentShape(Rectangle()).onTapGesture { dialog.cancelEitherRecording() })
        .onAppear { dialog.lookUpRecommended() }
        .onDisappear { dialog.stopListening() }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText)).textCase(.uppercase)
    }

    private var characterRow: some View {
        HStack(alignment: .top, spacing: MagicKeyLayout.tileGap) {
            tile
            if settings.config.magicChord != nil { noneChoice }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var tile: some View {
        let recording = dialog.stage == .recordingCharacter
        let selected = characterOn && !recording
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let border: Color = recording || selected ? Color.accentColor : Color.magicKey(MagicKeyPalette.border)
        let borderWidth: CGFloat = recording ? 2 : (selected ? 1.5 : 1)
        let fill: Color = selected ? Color.accentColor.opacity(0.15) : Color.clear
        let label = tileLabel(recording: recording)
        return Button { characterClicked() } label: {
            label
                .padding(.horizontal, MagicKeyLayout.tileSidePadding).padding(.vertical, 10)
                .frame(minWidth: MagicKeyLayout.noneTileMinWidth, maxHeight: .infinity)
                .background(shape.fill(fill))
                .overlay(shape.strokeBorder(border, lineWidth: borderWidth))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(MagicKeyPopoverText.character)
        .accessibilityValue(MagicKeyNames.spoken(trigger))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(MagicKeyPopoverText.characterHint)
        .help(MagicKeyPopoverText.characterHint)
    }

    private func tileLabel(recording: Bool) -> some View {
        let atStart = Text(MagicKeyPopoverText.atLineStart).font(.caption2).foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
        let press = Text(MagicKeyPopoverText.pressCharacter).font(.caption2).foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
        return VStack(spacing: 6) {
            ZStack {
                KeyCap(symbol: recording ? "" : trigger, size: MagicKeyLayout.characterKeySize, alone: 1)
                if recording { BlinkingCaret() }
            }
            ZStack {
                if recording {
                    atStart.lineLimit(1).fixedSize().hidden().accessibilityHidden(true)
                    press.lineLimit(1).fixedSize()
                } else {
                    atStart.lineLimit(1).fixedSize()
                    press.lineLimit(1).fixedSize().hidden().accessibilityHidden(true)
                }
            }
        }
    }

    private func characterClicked() {
        if characterOn { dialog.startRecordingCharacter() } else { dialog.chooseCharacter() }
    }

    private var noneChoice: some View {
        let selected = !characterOn
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let fill: Color = selected ? Color.accentColor.opacity(0.15) : Color.clear
        let border: Color = selected ? Color.accentColor : Color.magicKey(MagicKeyPalette.border)
        let label = Text(MagicKeyPopoverText.noneChoice).font(.callout)
        return Button { dialog.chooseNone() } label: {
            (selected ? label.fontWeight(.medium) : label)
                .foregroundStyle(Color.primary)
                .padding(.horizontal, MagicKeyLayout.tileSidePadding)
                .frame(minWidth: MagicKeyLayout.noneTileMinWidth, maxHeight: .infinity)
                .background(shape.fill(fill))
                .overlay(shape.strokeBorder(border, lineWidth: selected ? 1.5 : 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(MagicKeyPopoverText.noneHelp)
        .accessibilityHint(MagicKeyPopoverText.noneHelp)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func slot<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: MagicKeyLayout.slotHeight, maxHeight: MagicKeyLayout.slotHeight, alignment: .leading)
    }

    private var characterSlot: some View {
        slot {
            switch dialog.stage {
            case .recordingCharacter:
                Text(MagicKeyPopoverText.escToCancel)
                    .font(.system(size: MagicKeyLayout.footerFontSize))
                    .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
            case let .characterRefused(message):
                ChordInlineText.text(message, fontSize: MagicKeyLayout.problemFontSize)
                    .font(.system(size: MagicKeyLayout.problemFontSize))
                    .foregroundStyle(Color.magicKey(MagicKeyPalette.problemText))
                    .accessibilityLabel(ChordInlineText.spoken(message, language: UIText.language))
            default:
                Color.clear
            }
        }
    }

    @ViewBuilder private var tryAnotherCharacter: some View {
        if case .characterRefused = dialog.stage {
            Button(MagicKeyPopoverText.tryAnother) { dialog.tryAnotherCharacter() }.buttonStyle(MagicKeyButtonStyle(prominent: true))
        }
    }

    private var chip: some View {
        HStack(spacing: 5) {
            MagicKeyCaps(chord: MagicChord.recommended, height: MagicKeyLayout.recommendedKeyHeight)
            Text(MagicKeyPopoverText.recommended).font(.caption.weight(.semibold))
                .foregroundStyle(Color.magicKey(MagicKeyPalette.recommendedText))
        }
        .lineLimit(1)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background { Capsule().fill(Color.magicKey(MagicKeyPalette.border)).overlay { Capsule().inset(by: 1).fill(Color(nsColor: .windowBackgroundColor)) } }
        .fixedSize()
        .onTapGesture { dialog.recordRecommended() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(MagicChord.spokenName(MagicChord.recommended, language: UIText.language) + ", " + MagicKeyPopoverText.recommended)
        .accessibilityAction { dialog.recordRecommended() }
    }

    private var combinationSlot: some View {
        slot {
            switch dialog.stage {
            case .recording:
                Text(MagicKeyPopoverText.escToCancel)
                    .font(.system(size: MagicKeyLayout.footerFontSize))
                    .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
            case let .verdict(verdict):
                verdictLine(verdict)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(ChordInlineText.spoken(verdict.spoken ?? verdict.text, language: UIText.language))
            default:
                footer
            }
        }
    }

    @ViewBuilder private var detailSlot: some View {
        if case let .verdict(verdict) = dialog.stage, let detail = verdict.detail {
            slot {
                Text(detail)
                    .font(.system(size: MagicKeyLayout.problemFontSize))
                    .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
            }
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func verdictLine(_ verdict: MagicKeyVerdict) -> some View {
        let text = ChordInlineText.text(verdict.text, fontSize: MagicKeyLayout.problemFontSize)
        if verdict.warning {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.magicKey(MagicKeyPalette.warning))
                    .accessibilityHidden(true)
                text.foregroundStyle(.primary)
            }
            .font(.system(size: MagicKeyLayout.problemFontSize))
        } else {
            text
                .font(.system(size: MagicKeyLayout.problemFontSize))
                .foregroundStyle(Color.magicKey(verdict.isProblem ? MagicKeyPalette.problemText : MagicKeyPalette.secondaryText))
        }
    }

    @ViewBuilder private var verdictButtons: some View {
        if case let .verdict(verdict) = dialog.stage, !verdict.buttons.isEmpty || verdict.opens != nil {
            HStack(spacing: MagicKeyLayout.buttonGap) {
                ForEach(verdict.buttons, id: \.self) { button in
                    switch button {
                    case .tryAnother:
                        Button(MagicKeyPopoverText.tryAnother) { dialog.tryAnother() }.buttonStyle(MagicKeyButtonStyle(prominent: true))
                    case .useAnyway:
                        Button(MagicKeyPopoverText.useAnyway) { dialog.useAnyway() }.buttonStyle(MagicKeyButtonStyle(prominent: false))
                    }
                }
                if let opens = verdict.opens { Button(opens.title) { opens.perform() }.buttonStyle(MagicKeyButtonStyle(prominent: false)) }
            }
        }
    }

    @ViewBuilder private var footer: some View {
        let line = Text(MagicKeyPopoverText.footer)
            .font(.system(size: MagicKeyLayout.footerFontSize))
            .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
        if dialog.stage == .recordingCharacter {
            line.hidden().accessibilityHidden(true)
        } else {
            line
        }
    }
}

private struct BlinkingCaret: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private nonisolated static func caret(dark: Bool) -> MagicKeyPalette.RGB {
        var accent = MagicKeyPalette.RGB(red: 0, green: 0.48, blue: 1)
        NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            guard let color = NSColor.controlAccentColor.usingColorSpace(.sRGB) else { return }
            accent = MagicKeyPalette.RGB(red: Double(color.redComponent), green: Double(color.greenComponent), blue: Double(color.blueComponent))
        }
        return MagicKeyPalette.caret(accent: accent, dark: dark)
    }

    private var bar: some View {
        RoundedRectangle(cornerRadius: MagicKeyLayout.caretWidth / 2)
            .fill(Color.magicKey { Self.caret(dark: $0) })
            .frame(width: MagicKeyLayout.caretWidth, height: MagicKeyLayout.caretHeight)
    }

    var body: some View {
        Group {
            if reduceMotion {
                bar
            } else {
                TimelineView(.periodic(from: start, by: MagicKeyLayout.caretBlink)) { context in
                    bar.opacity(MagicKeyLayout.caretVisible(elapsed: context.date.timeIntervalSince(start)) ? 1 : 0)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
