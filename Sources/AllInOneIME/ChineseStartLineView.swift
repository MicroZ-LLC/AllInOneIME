import AllInOneIMECore
import SwiftUI

struct ChineseStartLineView: View {
    @ObservedObject var settings: SettingsModel
    @ObservedObject private var start = ChineseStart.shared
    @ObservedObject private var packs = LanguagePackManager.shared

    private var pack: ChineseStartLine.Pack {
        switch packs.state(.chinesePinyin) {
        case .notInstalled: .missing
        case let .downloading(share): .downloading(share)
        case .installed: .ready
        case let .failed(reason): .failed(reason)
        }
    }

    private var current: ChineseTyping {
        ChineseTyping(scheme: settings.config.typedPinyin, characters: settings.config.typedChinese)
    }

    private var line: ChineseStartLine? {
        let setup: ChineseSetup = if case .chosen = start.setup { .chosen(current) } else { start.setup }
        return ChineseStartLine.make(setup, pack: pack, language: UIText.language)
    }

    var body: some View {
        if let line {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { content(line) }
                VStack(alignment: .leading, spacing: 4) { content(line) }
            }
            .font(.callout)
            .onChange(of: announced(line)) { _, _ in PanelAccessibility.announce(line.spoken) }
        }
    }

    private func announced(_ line: ChineseStartLine) -> String {
        if case .downloading = pack { return "downloading" }
        return line.spoken
    }

    @ViewBuilder private func content(_ line: ChineseStartLine) -> some View {
        Text(line.text)
            .lineLimit(1)
            .accessibilityLabel(line.spoken)
            .accessibilityHint(line.help ?? "")
            .help(line.help ?? "")
        HStack(spacing: 8) {
            if line.action == .retry, let title = line.actionTitle {
                Button(title) { start.retry() }
                if let change = line.changeTitle { Menu(change) { changeItems }.fixedSize() }
            } else if line.action == .change, let title = line.actionTitle {
                Menu(title) { changeItems }.fixedSize()
            } else if line.choices.count > 3 {
                Menu(line.chooseTitle) { choiceItems(line) }.fixedSize()
            } else {
                choiceItems(line)
            }
        }
    }

    @ViewBuilder private func choiceItems(_ line: ChineseStartLine) -> some View {
        let shuangpin = line.choices.filter(\.scheme.isShuangpin).count
        ForEach(line.choices.indices, id: \.self) { index in
            let choice = line.choices[index]
            if shuangpin == 1, line.choices.count > 3, choice.scheme.isShuangpin {
                schemes(of: choice)
            } else {
                Button(line.choiceTitles[index]) { start.choose(choice, in: settings) }
            }
        }
    }

    @ViewBuilder private var changeItems: some View {
        ForEach(TypingWay.allCases, id: \.self) { way in
            if way == .shuangpin {
                schemes(of: current)
            } else {
                Button(way.name(in: UIText.language)) {
                    start.choose(current.changed(to: way.scheme(shuangpin: .xiaohe)), in: settings)
                }
            }
        }
    }

    private func schemes(of typing: ChineseTyping) -> some View {
        Menu(TypingWay.shuangpin.name(in: UIText.language)) {
            ForEach(PinyinScheme.shuangpin, id: \.self) { scheme in
                Button(scheme.shuangpinName(in: UIText.language)) {
                    start.choose(typing.changed(to: scheme), in: settings)
                }
            }
        }
    }
}
