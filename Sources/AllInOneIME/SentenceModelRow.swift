import AllInOneIMECore
import SwiftUI

extension LanguagePackManager {
    func addOnsRemoved(with pack: LanguagePack) -> String {
        pack.addOns.filter(isInstalled).map { addOn in
            tr("「\(addOn.name.text(chinese: true))」（\(sizeText(addOn))）也会一起删除。",
               " \(addOn.name.en) (\(sizeText(addOn))) is deleted with it.")
        }.joined()
    }
}

struct LanguagePackInfoRows: View {
    let pack: LanguagePack
    let model: SettingsModel
    let remove: () -> Void
    @ObservedObject private var packs = LanguagePackManager.shared

    var body: some View {
        if case let .installed(record) = packs.state(pack) {
            let size = packs.sizeText(pack)
            LabeledContent {
                Button(tr("移除…", "Remove…"), action: remove)
            } label: {
                titled(tr("语言包", "Language pack"),
                       record.source == .library
                       ? tr("\(record.version) · \(size) · 从语言包库下载", "\(record.version) · \(size) · downloaded from the language library")
                       : tr("\(record.version) · \(size) · 更新时从旧版本留下，没有重新下载",
                            "\(record.version) · \(size) · kept from the earlier version when updating, not downloaded"))
            }
            .task { await packs.askForAddOns(of: pack) }
        }
        if pack.addOns.contains(.chineseSentences), packs.isInstalled(pack) {
            SentenceModelRow(model: model)
        }
    }
}

struct SentenceModelRow: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject private var packs = LanguagePackManager.shared
    @State private var heldBackFile: String?
    @State private var confirmsRemoval = false
    private let pack = LanguagePack.chineseSentences

    var body: some View {
        if isDownloading || SentenceModel.showsRow(
            typing: model.config.typedPinyin, installed: packs.isInstalled(pack), offered: packs.offersSentenceModel) {
            row
                .task(id: "\(packs.isInstalled(pack)) \(model.config.typedPinyin.rawValue)") {
                    let (user, scheme) = (RimeDirectories.user, model.config.typedPinyin)
                    heldBackFile = await Task.detached { SentenceModel.heldBackFile(userDirectory: user, scheme: scheme) }.value
                }
                .confirmationDialog(tr("移除\(pack.name.text(chinese: true))", "Remove \(pack.name.en)"),
                                    isPresented: $confirmsRemoval) {
                    Button(tr("移除", "Remove"), role: .destructive) { packs.remove(pack) }
                    Button(tr("取消", "Cancel"), role: .cancel) {}
                }
        }
    }

    private var isDownloading: Bool {
        if case .downloading = packs.state(pack) { return true }
        return false
    }

    @ViewBuilder private var row: some View {
        switch packs.state(pack) {
        case .notInstalled:
            LabeledContent {
                Button(tr("下载", "Download")) { packs.download(pack) }
            } label: {
                sourced(titled(UIText.sentenceModelTitle, UIText.sentenceModelNote))
            }
        case let .downloading(share):
            LabeledContent {
                HStack(spacing: 8) {
                    progress(share)
                    Button(tr("取消", "Cancel")) { packs.cancel(pack) }
                }
            } label: {
                sourced(titled(UIText.sentenceModelTitle, tr("下载完就能用，不用重启", "Ready when it's done, no restart")))
            }
        case let .failed(message):
            LabeledContent {
                Button(tr("重试", "Retry")) { packs.download(pack) }
            } label: {
                sourced(titled(UIText.sentenceModelTitle, message))
            }
        case let .installed(record):
            LabeledContent {
                Button(tr("移除…", "Remove…")) { confirmsRemoval = true }
            } label: {
                sourced(titled(UIText.sentenceModelTitle,
                               heldBackFile.map(UIText.sentenceModelHeldBack) ?? "\(record.version) · \(packs.sizeText(pack))"))
            }
        }
    }

    private func sourced(_ title: some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title
            Link(UIText.sentenceModelSource, destination: SentenceModel.sourcePage).font(.callout)
        }
    }

    @ViewBuilder private func progress(_ share: Double?) -> some View {
        if let share {
            let percent = "\(Int(share * 100))%"
            ProgressView(value: share)
                .frame(width: 140)
                .accessibilityLabel("\(UIText.sentenceModelTitle) \(percent)")
            Text(percent).monospacedDigit().foregroundStyle(.secondary)
        } else {
            ProgressView().controlSize(.small).accessibilityLabel(UIText.sentenceModelTitle)
        }
    }
}
