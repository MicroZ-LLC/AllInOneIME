import AllInOneIMECore
import SwiftUI

/// Common's magic key section: the key in use drawn as a real Mac key, what it does and how a command is typed with it,
/// and under that the symbols it can be (`Config.commandTriggers`) as a row of keys, the one in use in the accent color
/// (`MagicKeyRow`). One click on a key chooses it: no menu, no second step. Still the config's
/// `commandTrigger`. For VoiceOver the top is one element, "Magic key: @", and the row a radio group.
struct MagicKeyCard: View {
    @ObservedObject var model: SettingsModel

    private var trigger: String { model.config.commandTrigger }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: Self.gap) {
                    MagicKeyCap(symbol: trigger, size: Self.keySize)
                        .keyboardFrame(padding: Self.framePadding, keySize: Self.keySize)
                    summary
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("魔法键：", "Magic key: ") + trigger)
                .accessibilityHint(SettingsSpot.magicKey.note ?? "")
                // Under the words, not under the key: the key and the row read as the one in use and the others.
                MagicKeyRow(trigger: $model.config.commandTrigger)
                    .padding(.leading, Self.keySize + 2 * Self.framePadding + Self.gap)
            }
            .padding(.vertical, 6)
            .settingsRow(.magicKey, shown: model.spot)
        }
        .disabled(!model.canSave)
    }

    private static let keySize: CGFloat = 60
    private static let framePadding: CGFloat = 7
    private static let gap: CGFloat = 16

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(SettingsSpot.magicKey.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
            Text(SettingsSpot.magicKey.note ?? "").font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            effect
        }
        // In a narrow window the lines wrap only where they have to.
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What the key does, then a command as it is typed with it: "@ → command panel · e.g. @translate".
    private var effect: some View {
        HStack(alignment: .center, spacing: 5) {
            // Too small for two legends to be read: the symbol alone.
            KeyCap(symbol: trigger, size: 20, twoLegends: false)
            Image(systemName: "arrow.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            Text(tr("命令面板", "command panel")).foregroundStyle(.secondary)
            Text("·").foregroundStyle(.tertiary).padding(.horizontal, 2)
            Text(tr("例如 ", "e.g. ")).foregroundStyle(.secondary)
                + Text(trigger + "translate").monospaced().foregroundStyle(.primary)
        }
        .font(.callout)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }
}

/// The magic key drawn large as a key of a Mac keyboard (`KeyCap`), in its bit of the keyboard's frame, not a button:
/// it shows the key in use. A new choice presses it, and its legends roll over to the new ones, in under 0.2 s.
struct MagicKeyCap: View {
    let symbol: String
    var size: CGFloat = 60
    @State private var pressed = false

    var body: some View {
        KeyCap(symbol: symbol, size: size, pressed: pressed)
            .onChange(of: symbol) {
                withAnimation(.easeOut(duration: 0.06)) { pressed = true } completion: {
                    withAnimation(.spring(response: 0.16, dampingFraction: 0.55)) { pressed = false }
                }
            }
            .accessibilityHidden(true)
    }
}
