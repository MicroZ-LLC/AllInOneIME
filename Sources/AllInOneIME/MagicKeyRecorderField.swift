import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct MagicKeyRecorderField: View {
    @ObservedObject var dialog: MagicKeyDialog
    @ObservedObject var settings: SettingsModel

    private var recording: Bool { dialog.stage == .recording }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    var body: some View {
        Button {
            dialog.startRecording()
        } label: {
            content
                .padding(.horizontal, 10)
                .frame(height: MagicKeyLayout.recorderHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("魔法键", "Magic key"))
        .accessibilityValue(
            dialog.shownChord.map { MagicChord.spokenName($0, language: UIText.language) }
                ?? MagicKeyNames.spoken(settings.config.commandTrigger)
        )
        .accessibilityHint(MagicKeyPopoverText.fieldHint)
        .help(MagicKeyPopoverText.fieldHint)
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: MagicKeyLayout.recorderHeight)
        .background(shape.fill(Color(nsColor: .textBackgroundColor)))
        .overlay {
            shape.strokeBorder(recording ? Color.accentColor : Color.magicKey(MagicKeyPalette.border), lineWidth: recording ? 2 : 1)
        }
    }

    @ViewBuilder private var content: some View {
        if recording {
            Text(MagicKeyPopoverText.pressRecording).font(.system(size: MagicKeyLayout.footerFontSize))
                .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText)).lineLimit(1).fixedSize()
        } else if let chord = dialog.shownChord {
            MagicKeyCaps(chord: chord, height: MagicKeyLayout.recorderKeyHeight)
        } else {
            KeyCap(symbol: settings.config.commandTrigger, size: MagicKeyLayout.recorderKeyHeight, alone: 1)
        }
    }
}
