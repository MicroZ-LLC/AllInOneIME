import AllInOneIMECore
import SwiftUI

/// Common's second section, right under the field to say what to change (owner, 2026-11-29/30: the order fixed for all
/// later versions, request field first, magic key second; it must not move): the magic key, the symbol commands start
/// with, drawn as a key, with what it does and an example, Change ▾ at the right as the AI page's chosen row has it. A
/// click on the card opens the symbols to pick from (`Config.commandTriggers`), the one in use checked, as the row before
/// it did; it is still the config's `commandTrigger`. For VoiceOver the card is one element, "Magic key: ~", that opens
/// the same menu.
struct MagicKeyCard: View {
    @ObservedObject var model: SettingsModel

    private var trigger: String { model.config.commandTrigger }

    var body: some View {
        Section {
            Menu {
                // One of the symbols that type as themselves in every mode: picked, never typed, so there is nothing to
                // refuse. A toggle each: the menu's own checkmark on the one in use.
                ForEach(Config.commandTriggers, id: \.self) { symbol in
                    Toggle(symbol == "@" ? tr("@（默认）", "@ (default)") : symbol,
                           isOn: Binding(get: { model.config.commandTrigger == symbol },
                                         set: { if $0 { model.config.commandTrigger = symbol } }))
                }
            } label: {
                card.contentShape(Rectangle())
            }
            // Drawn by SwiftUI as a plain button: AppKit's pop-up would draw its own bezel around the card.
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel(tr("魔法键：", "Magic key: ") + trigger)
            .accessibilityHint(SettingsSpot.magicKey.note ?? "")
            .settingsRow(.magicKey, shown: model.spot)
        }
        .disabled(!model.canSave)
    }

    private var card: some View {
        HStack(spacing: 14) {
            MagicKeyCap(symbol: trigger)
            VStack(alignment: .leading, spacing: 3) {
                Text(SettingsSpot.magicKey.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                Text(SettingsSpot.magicKey.note ?? "").font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                // A command as it is typed with this key.
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(tr("例如 ", "e.g. ")).foregroundStyle(.secondary)
                    Text(trigger + "translate").monospaced().foregroundStyle(.primary)
                }
                .font(.callout)
            }
            // All the room but Change ▾'s: in a narrow window the line wraps only where it has to.
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(tr("更换 ▾", "Change ▾")).foregroundStyle(Color.accentColor).fontWeight(.medium).fixedSize()
        }
        .padding(.vertical, 6)
    }
}

/// The magic key drawn as a key: its symbol large, bold and monospaced on a rounded square tinted with the accent color,
/// a little deeper at its bottom edge, as a key is.
struct MagicKeyCap: View {
    let symbol: String
    var size: CGFloat = 52
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
        let dark = scheme == .dark
        Text(symbol)
            .font(.system(size: size * 0.62, weight: .bold, design: .monospaced))
            .foregroundStyle(Color.accentColor)
            .frame(width: size, height: size)
            .background {
                // Its bottom edge showing under an opaque face, which the tint is on.
                ZStack {
                    shape.fill(Color.accentColor.opacity(dark ? 0.45 : 0.3)).offset(y: 1.5)
                    shape.fill(Color(nsColor: .controlBackgroundColor))
                    shape.fill(Color.accentColor.opacity(dark ? 0.18 : 0.08))
                }
            }
            .overlay(shape.strokeBorder(Color.accentColor.opacity(dark ? 0.6 : 0.4), lineWidth: 1))
            .accessibilityHidden(true)
    }
}
