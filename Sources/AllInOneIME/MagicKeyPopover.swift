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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                MagicKeyRecorderField(dialog: dialog, settings: settings)
                if dialog.suggestion != nil { chip }
            }
            message
            detailSlot
            verdictButtons
        }
        .padding([.top, .horizontal], MagicKeyLayout.popoverPadding)
        .padding(.bottom, MagicKeyLayout.popoverBottomPadding)
        .frame(width: MagicKeyLayout.popoverWidth)
        .background(Color.clear.contentShape(Rectangle()).onTapGesture { dialog.cancelRecording() })
        .onAppear { dialog.shown() }
        .onDisappear { dialog.stopListening() }
    }

    private func slot<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: MagicKeyLayout.slotHeight, maxHeight: MagicKeyLayout.slotHeight, alignment: .leading)
    }

    private var chip: some View {
        HStack(spacing: 4) {
            MagicKeyCaps(chord: MagicChord.recommended, height: MagicKeyLayout.recommendedKeyHeight)
            Text(MagicKeyPopoverText.recommended).font(.caption.weight(.semibold))
                .foregroundStyle(Color.magicKey(MagicKeyPalette.recommendedText))
        }
        .lineLimit(1)
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background {
            Capsule().fill(Color.magicKey(MagicKeyPalette.border)).overlay {
                Capsule().inset(by: 1).fill(Color(nsColor: .windowBackgroundColor))
            }
        }
        .fixedSize()
        .onTapGesture { dialog.recordRecommended() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(
            MagicChord.spokenName(MagicChord.recommended, language: UIText.language) + ", " + MagicKeyPopoverText.recommended
        )
        .accessibilityAction { dialog.recordRecommended() }
    }

    private var message: some View {
        slot {
            switch dialog.stage {
            case let .refused(problem):
                ChordInlineText.text(problem, fontSize: MagicKeyLayout.problemFontSize)
                    .font(.system(size: MagicKeyLayout.problemFontSize))
                    .foregroundStyle(Color.magicKey(MagicKeyPalette.problemText))
                    .accessibilityLabel(ChordInlineText.spoken(problem, language: UIText.language))
            case let .verdict(verdict):
                verdictLine(verdict)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(ChordInlineText.spoken(verdict.spoken ?? verdict.text, language: UIText.language))
            default:
                Text(MagicKeyPopoverText.footer)
                    .font(.system(size: MagicKeyLayout.footerFontSize))
                    .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText))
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
        if case .refused = dialog.stage {
            Button(MagicKeyPopoverText.tryAnother) { dialog.tryAnother() }.buttonStyle(MagicKeyButtonStyle(prominent: true))
        }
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
}
