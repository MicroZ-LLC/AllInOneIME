import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct TranslateDemo: View {
    nonisolated static let plays: TimeInterval = 6
    nonisolated static let still: TimeInterval = 3.4
    private static let shiftDown: TimeInterval = 0.6
    private static let modeOn = shiftDown + TranslateMode.ShiftHold.toggleAfter
    private static let typing = (starts: TimeInterval(2), ends: TimeInterval(3.1))
    private static let returnKey = (shows: TimeInterval(3.2), down: TimeInterval(3.7), up: TimeInterval(4))
    private static let translated: TimeInterval = 4.7

    let time: TimeInterval

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            DemoField {
                Text(isTranslated ? "See you tomorrow" : FeatureDemo.typed(words, FeatureDemo.share(time, from: Self.typing.starts, to: Self.typing.ends)))
                    .underline(!isTranslated, color: Color.quietText)
                DemoCaret(lit: false)
            }
            HStack(spacing: 8) {
                languages
                if time >= Self.returnKey.down, !isTranslated {
                    Text(TranslateMode.Messages.make(language: UIText.language).translating).foregroundStyle(Color.quietText)
                }
            }
            .font(.system(size: 13))
            .opacity(FeatureDemo.share(time, from: Self.modeOn, to: Self.modeOn + 0.15))
            Spacer(minLength: 0)
            if time < Self.typing.starts {
                shiftKey
            } else if time >= Self.returnKey.shows {
                DemoKey(name: "↩", pressed: time >= Self.returnKey.down && time < Self.returnKey.up).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    private var isTranslated: Bool { time >= Self.translated }

    private var words: String { tr(" 明天见", " 明天见", key: "demo.magicKey.words").trimmingCharacters(in: .whitespaces) }

    private var languages: some View {
        Text(tr("中 → 英", "ZH → EN", key: "demo.translate.languages")).fontWeight(.medium)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Color.settings { $0 ? .init(hex: 0x272836) : .init(hex: 0xFFFFFF) }, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private var shiftKey: some View {
        let held = FeatureDemo.share(time, from: Self.shiftDown, to: Self.modeOn)
        return HStack(spacing: 12) {
            DemoKey(name: "Shift", pressed: held > 0 && held < 1, width: 64)
            Capsule().fill(Color.primary.opacity(0.12)).frame(width: 96, height: 4)
                .overlay(alignment: .leading) { Capsule().fill(Color.settingsAccent).frame(width: 96 * held, height: 4) }
                .opacity(held > 0 ? 1 : 0)
        }
    }
}
