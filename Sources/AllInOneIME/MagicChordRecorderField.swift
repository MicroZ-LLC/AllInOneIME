import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct MagicChordRecorderField: View {
    @ObservedObject var dialog: MagicKeyDialog
    @ObservedObject var settings: SettingsModel

    private var recording: Bool { dialog.stage == .recording }
    private var removable: Bool { dialog.stage == .idle && settings.config.magicChord != nil }

    var body: some View {
        HStack(spacing: 6) {
            Button { dialog.startRecording() } label: {
                content.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(MagicKeyPopoverText.combination)
            .accessibilityValue(settings.config.magicChord.map { MagicChord.name($0, language: UIText.language) }
                                ?? MagicKeyPopoverText.none)
            .accessibilityHint(MagicKeyPopoverText.fieldHint)
            .help(MagicKeyPopoverText.fieldHint)
            if removable {
                Button { dialog.removeChord() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).imageScale(.large)
                }
                .buttonStyle(.plain)
                .help(MagicKeyPopoverText.remove)
                .accessibilityLabel(MagicKeyPopoverText.remove)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .textBackgroundColor)))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(recording ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: recording ? 2 : 1)
        }
    }

    @ViewBuilder private var content: some View {
        if !recording, let chord = dialog.shownChord {
            MagicKeyCaps(keys: MagicChord.keys(chord, language: UIText.language), height: 26, wide: 48)
        } else {
            Text(MagicKeyPopoverText.press).font(.callout).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}
