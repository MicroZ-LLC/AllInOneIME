import AllInOneIMECore
import SwiftUI

struct MoreInputLanguages: View {
    var body: some View {
        Text(tr("更多输入语言即将支持", "More input languages are coming"))
        Section(OutputLanguage.japanese.name(in: UIText.language)) {
            Text(UIText.japaneseInputNote)
        }
    }
}
