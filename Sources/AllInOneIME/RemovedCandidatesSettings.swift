import AllInOneIMECore
import SwiftUI

struct RemovedCandidatesSection: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        BlockSection {
            let removed = Array(model.config.removedCandidates.reversed())
            Text(removed.isEmpty ? tr("还没有", "None yet") : tr("\(removed.count) 个，新的在前", "\(removed.count), the newest first"))
                .foregroundStyle(.secondary)
            if !removed.isEmpty {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: 6) {
                        ForEach(Array(removed.enumerated()), id: \.offset) { _, text in chip(text) }
                    }
                }
                .frame(maxHeight: 180)
            }
        } header: {
            SectionTitle(tr("删掉的候选词", "Removed candidates"), icon: CandidateView.Icon(symbol: "eye.slash", color: .systemTeal))
                .settingsRow(.removedCandidates, shown: model.spot)
        } footer: {
            Text(tr("在候选词上点右键（或按 ⌃⌦ 删除高亮的那个），它就不会再出现，学到的也一并忘掉。点 ✕ 恢复。",
                    "Right-click a candidate (or press ⌃⌦ for the highlighted one) and it no longer comes up; what was learned of it is forgotten too. ✕ brings it back."))
                .font(BlockLayout.note).foregroundStyle(.secondary)
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(!model.canSave)
    }

    private func chip(_ text: String) -> some View {
        HStack(spacing: 2) {
            Text(text).lineLimit(1).truncationMode(.middle)
            Button { model.restoreCandidate(text) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.quietText) }
                .buttonStyle(.borderless)
                .help(tr("恢复\(text)", "Restore \(text)"))
                .accessibilityLabel(tr("恢复\(text)", "Restore \(text)"))
        }
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Color.secondary.opacity(0.1), in: Capsule())
    }
}
