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
            caption(MagicKeyPopoverText.character)
            characterRow
            refusedCharacter
            caption(MagicKeyPopoverText.combination).padding(.top, 2)
            HStack(spacing: 10) {
                MagicChordRecorderField(dialog: dialog, settings: settings)
                if dialog.suggestion != nil { chip }
            }
            .disabled(dialog.stage == .recordingCharacter)
            .opacity(dialog.stage == .recordingCharacter ? MagicKeyLayout.dimmedOpacity : 1)
            result
            footer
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

    @ViewBuilder private var refusedCharacter: some View {
        if case let .characterRefused(message) = dialog.stage {
            VStack(alignment: .leading, spacing: 8) {
                ChordInlineText.text(message, fontSize: MagicKeyLayout.problemFontSize)
                    .font(.system(size: MagicKeyLayout.problemFontSize))
                    .foregroundStyle(Color.magicKey(MagicKeyPalette.problemText))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(ChordInlineText.spoken(message, language: UIText.language))
                Button(MagicKeyPopoverText.tryAnother) { dialog.tryAnotherCharacter() }.buttonStyle(MagicKeyButtonStyle(prominent: true))
            }
        } else if dialog.stage == .recordingCharacter {
            Text(MagicKeyPopoverText.escToCancel)
                .font(.system(size: MagicKeyLayout.footerFontSize))
                .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
                .fixedSize(horizontal: false, vertical: true)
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

    @ViewBuilder private var result: some View {
        if case let .verdict(verdict) = dialog.stage {
            VStack(alignment: .leading, spacing: 8) {
                ChordInlineText.text(verdict.text, fontSize: MagicKeyLayout.problemFontSize)
                    .font(.system(size: MagicKeyLayout.problemFontSize))
                    .foregroundStyle(Color.magicKey(verdict.isProblem ? MagicKeyPalette.problemText : MagicKeyPalette.secondaryText))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(ChordInlineText.spoken(verdict.spoken ?? verdict.text, language: UIText.language))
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
    }

    private var showsProblem: Bool {
        switch dialog.stage {
        case .characterRefused: return true
        case let .verdict(verdict): return verdict.isProblem
        default: return false
        }
    }

    @ViewBuilder private var footer: some View {
        if !showsProblem {
            Text(dialog.stage == .recording ? MagicKeyPopoverText.escToCancel : MagicKeyPopoverText.footer)
                .font(.system(size: MagicKeyLayout.footerFontSize))
                .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
                .fixedSize(horizontal: false, vertical: true)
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
