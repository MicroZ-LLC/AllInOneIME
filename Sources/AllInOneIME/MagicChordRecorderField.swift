import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct MagicChordRecorderField: View {
    @ObservedObject var dialog: MagicKeyDialog
    @ObservedObject var settings: SettingsModel

    private var recording: Bool { dialog.stage == .recording }
    private var removable: Bool { dialog.allowsRemove && settings.config.magicChord != nil }

    var body: some View {
        HStack(spacing: 6) {
            Button { dialog.startRecording() } label: {
                content
                    .padding(.leading, 10).padding(.trailing, removable ? 0 : 10)
                    .frame(height: MagicKeyLayout.recorderHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(MagicKeyPopoverText.combination)
            .accessibilityValue(settings.config.magicChord.map { MagicChord.spokenName($0, language: UIText.language) }
                                ?? MagicKeyPopoverText.none)
            .accessibilityHint(MagicKeyPopoverText.fieldHint)
            .help(MagicKeyPopoverText.fieldHint)
            if removable {
                Button { dialog.removeChord() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText)).imageScale(.large)
                }
                .buttonStyle(.plain)
                .help(MagicKeyPopoverText.remove)
                .accessibilityLabel(MagicKeyPopoverText.remove)
                .padding(.trailing, 10)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: MagicKeyLayout.recorderHeight)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .textBackgroundColor)))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(recording ? Color.accentColor : Color.magicKey(MagicKeyPalette.border), lineWidth: recording ? 2 : 1)
        }
    }

    @ViewBuilder private var content: some View {
        if !recording, let chord = dialog.shownChord {
            MagicKeyCaps(chord: chord, height: MagicKeyLayout.recorderKeyHeight)
        } else {
            Text(recording ? MagicKeyPopoverText.pressRecording : MagicKeyPopoverText.press).font(.callout)
                .foregroundStyle(Color.magicKey(MagicKeyPalette.secondaryText)).lineLimit(1).fixedSize()
        }
    }
}
