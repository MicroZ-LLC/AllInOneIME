import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct FeatureDemoView: View {
    let demo: FeatureDemo
    let time: TimeInterval

    var body: some View {
        ZStack(alignment: .topLeading) {
            DemoGround()
            Group {
                switch demo {
                case .magicKey: MagicKeyDemo(time: time)
                case .autocomplete: AutocompleteDemo(time: time)
                case .voice: VoiceDemo(time: time)
                case .clipboard: ClipboardDemo(time: time)
                case .hideSensitive: HideSensitiveDemo(time: time)
                case .translate: TranslateDemo(time: time)
                }
            }
            .padding(16)
        }
        .frame(width: FeatureDemo.size.width, height: FeatureDemo.size.height, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .font(.system(size: 14))
        .lineLimit(1)
    }
}

private struct DemoGround: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color.settings { $0 ? .init(hex: 0x15161F) : .init(hex: 0xEBEBEB) }
            if scheme == .dark {
                RadialGradient(colors: [Color.settingsGlow, .clear], center: UnitPoint(x: 0.15, y: 0), startRadius: 0, endRadius: 220)
            }
        }
    }
}

struct DemoField<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 0) { content }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, minHeight: 36, maxHeight: 36, alignment: .leading)
            .blockGround(radius: 10)
    }
}

struct DemoCaret: View {
    var lit = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark, ground: PanelLight.Ground = dark ? .dark : .light
        Capsule().fill(Color.settings { PanelLight.caret(dark: $0) }).frame(width: 2, height: 18).padding(.horizontal, 1)
            .background(alignment: .leading) {
                if lit {
                    EllipticalGradient(colors: [Color(ground.near).opacity(0.55), Color(ground.far).opacity(0.18), .clear], center: .leading,
                                       startRadiusFraction: 0, endRadiusFraction: 0.5)
                        .frame(width: 130, height: 34).offset(x: 2)
                }
            }
            .frame(width: 4, alignment: .leading)
    }
}

private struct DemoRows: View {
    let rows: [(title: String, name: String)]
    let chosen: Int

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                HStack {
                    Text(row.title)
                    Spacer(minLength: 6)
                    Text(row.name).font(.system(size: 12)).opacity(0.75)
                }
                .padding(.horizontal, 9).frame(height: 27)
                .foregroundStyle(index == chosen ? Color(PanelLight.chosenInk) : Color.primary)
                .background {
                    if index == chosen {
                        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.settings { PanelLight.chosenFill(dark: $0) })
                    }
                }
            }
        }
        .padding(5)
        .background(Color.settings { $0 ? .init(hex: 0x272836) : .init(hex: 0xFFFFFF) }, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 9, y: 5)
    }
}

struct DemoKey: View {
    let name: String
    var pressed = false
    var width: CGFloat = 52

    var body: some View {
        KeyCap(symbol: name, size: 34, width: width, alone: 1, pressed: pressed)
            .shadow(color: pressed ? Color.settingsAccent.opacity(0.7) : .clear, radius: 8)
    }
}

private struct MagicKeyDemo: View {
    let time: TimeInterval

    var body: some View {
        let words = tr(" 明天见", " 明天见", key: "demo.magicKey.words"), result = "See you tomorrow"
        let command = "translate" + words, done = time >= 4.3
        let share = FeatureDemo.share(time, from: 1, to: 2.8), chord = UIText.magicChord, trigger = UIText.commandPrefix
        VStack(alignment: .leading, spacing: 10) {
            DemoField {
                Text(done ? result : time < 0.45 ? "" : trigger + FeatureDemo.typed(command, share))
                DemoCaret(lit: !done)
            }
            if time >= 0.45, !done {
                if share < 1 {
                    DemoRows(rows: [(BuiltinText.title(of: .translate), trigger + "translate"), (BuiltinText.title(of: .improve), trigger + "improve")],
                             chosen: 0)
                } else {
                    DemoRows(rows: [("1  " + result, "")], chosen: 0)
                }
            }
            Spacer(minLength: 0)
            if time > 3.6 {
                DemoKey(name: "↩", pressed: time < 4.3).frame(maxWidth: .infinity, alignment: .trailing)
            } else if let chord, time < 0.45 {
                MagicKeyCaps(chord: chord, height: 34)
            }
        }
    }
}

private struct AutocompleteDemo: View {
    let time: TimeInterval

    var body: some View {
        let text = AutocompleteExampleText.current, moment = text.timeline.moment(at: time)
        VStack(spacing: 24) {
            DemoField {
                Text(text.typed.prefix(moment.typedLetters))
                if moment.taken { Text(text.suggestion) }
                DemoCaret(lit: moment.suggestionShown).opacity(moment.caretShown ? 1 : 0)
                if !moment.taken { Text(text.suggestion).foregroundStyle(Color(nsColor: .suggestionGray)).opacity(moment.suggestionOpacity) }
            }
            DemoKey(name: "Tab", pressed: moment.keyPressed && !moment.taken).opacity(moment.taken ? 1 : moment.suggestionOpacity)
        }
        .padding(.top, 14)
    }
}

private struct VoiceDemo: View {
    let time: TimeInterval

    private var speaking: Bool { time > 0.6 && time < 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            DemoField {
                Text(FeatureDemo.typed(tr("十分钟后楼下见。", "See you downstairs in ten."), FeatureDemo.share(time, from: 3.2, to: 3.6)))
                DemoCaret(lit: false)
            }
            HStack(spacing: 20) {
                DemoKey(name: "fn", pressed: speaking)
                HStack(spacing: 4) {
                    ForEach(0..<17, id: \.self) { index in
                        Capsule().fill(Color.settingsAccent).frame(width: 4, height: height(index))
                    }
                }
                .frame(height: 36).opacity(speaking ? 1 : 0.35)
            }
        }
    }

    private func height(_ index: Int) -> CGFloat {
        guard speaking else { return 4 }
        let place = Double(index)
        let fast: Double = sin(time * 5.1 + place * 1.3), slow: Double = sin(time * 2.3 + place * 0.6)
        return CGFloat(6 + 24 * abs(fast * slow))
    }
}

private struct ClipboardDemo: View {
    let time: TimeInterval

    var body: some View {
        let copied = [tr("会议改到三点", "The meeting moved to 3"), "https://example.com", tr("上海路 12 号", "12 Station Road")]
        let done = time >= 3.3
        VStack(alignment: .leading, spacing: 10) {
            DemoField {
                Text(done ? copied[2] : "")
                DemoCaret(lit: false)
            }
            if time > 0.6, !done {
                DemoRows(rows: copied.enumerated().map { ("\($0.offset + 1)  \($0.element)", "") }, chosen: time < 1.7 ? 0 : time < 2.2 ? 1 : 2)
            }
        }
    }
}

private struct HideSensitiveDemo: View {
    let time: TimeInterval

    var body: some View {
        let back = time > 3.9
        VStack(alignment: .leading, spacing: 5) {
            caption(tr("你写的", "What you write"))
            line(tr("回复 ", "Reply to "), hidden: false, tr("，周五见", ", see you Friday"))
            if time > 1.2 {
                VStack(alignment: .leading, spacing: 5) {
                    caption(back ? tr("放回你这里的", "What you get back") : tr("发给 AI 的", "Sent to the AI"))
                    if back {
                        line(tr("你好 ", "Hi "), hidden: false, tr("，周五见！", ", see you Friday!"))
                    } else {
                        line(tr("回复 ", "Reply to "), hidden: true, tr("，周五见", ", see you Friday"))
                    }
                }
                .padding(.top, 5).opacity(FeatureDemo.share(time, from: 1.2, to: 1.6))
            }
        }
        .font(.system(size: 13))
        .padding(.top, -6)
    }

    private func caption(_ text: String) -> some View { Text(text).font(.system(size: 12)).foregroundStyle(Color.quietText) }

    private func line(_ before: String, hidden: Bool, _ after: String) -> some View {
        DemoField {
            Text(before)
            Text(verbatim: hidden ? "[EMAIL_1]" : "lin@example.com").padding(.horizontal, 5).padding(.vertical, 1)
                .background(Color.settingsAccent.opacity(0.22), in: RoundedRectangle(cornerRadius: 5))
            Text(after)
        }
    }
}
