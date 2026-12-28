import AllInOneIMECore
import AppKit
import SwiftUI

struct CandidatePanelRows: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        layoutRow
            .onChange(of: model.config.candidateLayout) { model.save() }
        keyHintsRow
            .onChange(of: model.config.keyHints) { model.save() }
    }

    private var layoutRow: some View {
        LabeledContent {
            Picker("", selection: $model.config.candidateLayout) {
                Text(tr("竖排", "Vertical")).tag(CandidateArrangement.vertical)
                Text(tr("横排", "Horizontal")).tag(CandidateArrangement.horizontal)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        } label: {
            explained(SettingsSpot.candidateLayout.title, Self.layoutNote(model.config.candidateLayout))
        }
        .settingsRow(.candidateLayout, shown: model.spot)
    }

    private var keyHintsRow: some View {
        BlockToggle(isOn: $model.config.keyHints) {
            titled(.keyHints)
        }
        .settingsRow(.keyHints, shown: model.spot)
    }

    static func layoutNote(_ layout: CandidateArrangement) -> String {
        layout == .horizontal
            ? tr("候选并排，像系统自带的输入法：← → 选词（拼音里先把光标移到末尾），↓ 展开五行，- = 翻页。",
                 "Candidates side by side, like the system's own: ← → choose (in pinyin, once the caret is at the end), ↓ opens five rows, - = turn the page.")
            : tr("选词（拼音、印地语）的候选一个一个往下排：↑↓ 选词，← → 或 - = 翻页。",
                 "Word candidates (pinyin, Hindi) one under the other: ↑↓ choose, ← → or - = turn the page.")
    }
}
