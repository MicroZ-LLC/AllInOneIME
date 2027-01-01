import AllInOneIMECore
import SwiftUI

struct StartChineseQuestion: View {
    let choices: [ChineseTyping]
    let choose: (ChineseTyping) -> Void
    let noChinese: () -> Void

    private var titles: [String] {
        ChineseStartLine.make(.ask(choices), pack: .missing, language: UIText.language)?.choiceTitles ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("你怎么打中文？", "Do you type Chinese?")).font(.system(size: 22, weight: .semibold))
                Text(tr("选一种，中文语言包会自己下载（约 34 MB）。以后可以在 设置 →「打字」里换。",
                        "Choose one, and the Chinese language pack downloads by itself (about 34 MB). You can change it later in Settings → Typing."))
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(choices.indices, id: \.self) { way($0) }
            }
            Spacer(minLength: 0)
            Button(tr("我不打中文", "I don't type Chinese"), action: noChinese).buttonStyle(.link)
        }
    }

    private func way(_ index: Int) -> some View {
        Button { choose(choices[index]) } label: {
            VStack(spacing: 2) {
                Text(titles[index]).fontWeight(.medium)
                if let chinese = chineseName(choices[index]) {
                    Text(chinese).font(.callout).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 40)
        }
        .controlSize(.large)
    }

    private func chineseName(_ typing: ChineseTyping) -> String? {
        let name = typing.name(in: "zh")
        return name == typing.name(in: UIText.language) ? nil : name
    }
}
