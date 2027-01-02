import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsView {
    var packRows: some View { ForEach(LanguagePack.catalog) { pack in packRow(pack) } }

    var showsPackRows: Bool {
        LanguagePack.catalog.contains { pack in
            switch packs.state(pack) {
            case .downloading, .failed: true
            case .notInstalled, .installed: false
            }
        }
    }

    func codeChip(_ coding: String) -> some View {
        let name = tr("代码", "Code") + " · " + CodingLanguagePack.title(of: coding, installed: codingPacks.installed)
        return HStack(spacing: 2) {
            Text(name).foregroundStyle(.secondary)
            Button { model.config.codingLanguage = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.quietText) }
                .buttonStyle(.borderless)
                .help(tr("移除\(name)", "Remove \(name)")).accessibilityLabel(tr("移除\(name)", "Remove \(name)"))
        }
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Color.secondary.opacity(0.1), in: Capsule())
    }

    var addInputMenu: some View {
        let languages = model.config.inputLanguages
        let missing = Language.allCases.filter { !languages.contains($0) }
        let full = languages.count >= Config.maxInputLanguages
        let codeAdded = model.config.codingLanguage != nil
        return Menu(tr("添加…", "Add…")) {
            ForEach(missing, id: \.self) { language in
                let download = !packs.isUsable(language)
                Button(SessionText.inputName(language, language: UIText.language, chinese: model.config.typedChinese)
                       + (download ? tr("（下载语言包）", " (downloads a language pack)") : "")) {
                    addInputLanguage(language)
                }
                .disabled(full || LanguagePack.for(language).map(isDownloading) ?? false)
            }
            if !missing.isEmpty { Divider() }
            MoreInputLanguages()
            if !codeAdded {
                Divider()
                Section(tr("代码", "Code")) {
                    ForEach(CodingLanguagePack.choices(model.config, installed: codingPacks.installed), id: \.language) { offered in
                        let download = !codingPacks.installed.contains { $0.language == offered.language }
                        Button(offered.title + (download ? tr("（下载语言包）", " (downloads a language pack)") : "")) {
                            CodeInputSettings.pick(offered.language, model: model)
                        }
                        .disabled(codingPacks.isDownloading(offered.language))
                    }
                }
            }
        }
        .addMenu(tr("添加输入语言", "Add an input language"),
                 full: full ? tr("最多 \(Config.maxInputLanguages) 种输入语言", "Up to \(Config.maxInputLanguages) input languages") : nil,
                 disabled: full && codeAdded)
    }

    @ViewBuilder func languageOptions(_ language: Language) -> some View {
        BlockSection {
            if language == .chinese { ChineseTypingRows(model: model) }
            if let pack = LanguagePack.for(language) {
                if !packs.isInstalled(pack) {
                    Label(tr("语言包下载完以后才能打\(pack.name.text(chinese: true))。", "\(pack.name.en) can be typed once its language pack has downloaded."),
                          systemImage: "arrow.down.circle")
                        .foregroundStyle(.secondary)
                }
                LanguagePackInfoRows(pack: pack, model: model) { packToDelete = pack }
            }
            switch language {
            case .chinese:
                fuzzyPinyinRows
            case .english:
                EmptyView()
            case .french:
                BlockPicker(selection: Binding(get: { model.config.keyboardLayout(for: .french) ?? "" },
                                          set: { model.config.keyboardLayouts[Language.french.rawValue] = $0 })) {
                    ForEach(KeyboardLayouts.latin, id: \.id) { layout in Text(layout.name).tag(layout.id) }
                } label: {
                    explained(tr("键盘布局", "Keyboard layout"),
                              tr("切到法语时按这个布局打字；死键（^、¨、´）也按它组合", "French types with this layout, its dead keys (^, ¨, ´) too"))
                }
                .pickerStyle(.menu)
            case .korean:
                Text(tr("두벌식（两套式）：按键位打字母，自动组成音节，比如 g k s → 한。Shift 打紧音（ㄲ ㄸ ㅃ ㅆ ㅉ）和 ㅒ ㅖ。",
                        "Dubeolsik (2-set): keys give jamo, composed into syllables as you type, e.g. g k s → 한. Shift for ㄲ ㄸ ㅃ ㅆ ㅉ and ㅒ ㅖ."))
                    .foregroundStyle(.secondary)
            case .hindi:
                Text(tr("用拉丁字母按发音打出天城文（namaste → नमस्ते）：空格上屏第一种写法，数字选别的。",
                        "Type it as it sounds in Latin letters for Devanagari (namaste → नमस्ते): Space puts in the first spelling, a digit another."))
                    .foregroundStyle(.secondary)
            }
        } footer: {
            if language == .chinese {
                Text(tr("改完词库会重新部署，一两秒生效。", "Applied in a second or two: the dictionaries are deployed again."))
                    .font(BlockLayout.note).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .disabled(!model.canSave)
    }

    private func addInputLanguage(_ language: Language) {
        guard let pack = LanguagePack.for(language), !packs.isInstalled(pack) else {
            model.store.addInputLanguage(language)
            return
        }
        let model = model
        packs.download(pack) {
            guard !model.config.inputLanguages.contains(language) else { return }
            model.store.addInputLanguage(language)
            model.save()
        }
    }

    private func isDownloading(_ pack: LanguagePack) -> Bool {
        if case .downloading = packs.state(pack) { return true }
        return false
    }

    @ViewBuilder private func packRow(_ pack: LanguagePack) -> some View {
        switch packs.state(pack) {
        case let .downloading(share):
            LabeledContent {
                HStack(spacing: 8) {
                    if let share {
                        ProgressView(value: share).frame(width: 140)
                        Text("\(Int(share * 100))%").monospacedDigit().foregroundStyle(.secondary)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Button(tr("取消", "Cancel")) { packs.cancel(pack) }
                }
            } label: {
                titled(tr("正在下载\(pack.name.text(chinese: true))语言包", "Downloading the \(pack.name.en) language pack"),
                       tr("下载完就能用，不用重启", "Ready when it's done, no restart"))
            }
        case let .failed(message):
            LabeledContent {
                Button(tr("重试", "Retry")) { if packs.isInstalled(pack) { packs.download(pack) } else { addInputLanguage(pack.language) } }
            } label: {
                titled(LanguagePackManager.failedTitle(pack, installed: packs.isInstalled(pack)), message)
            }
        case .notInstalled, .installed:
            EmptyView()
        }
    }

    func deletePack(_ pack: LanguagePack) {
        model.store.removePackLanguage(pack.language)
        packs.remove(pack)
    }

    func removeInputLanguage(_ language: Language) {
        model.store.removeInputLanguage(language)
        if !model.config.inputLanguages.contains(language), let pack = LanguagePack.for(language), packs.isInstalled(pack) {
            packToRemove = pack
        }
    }

    func addOutputLanguage(_ language: OutputLanguage) {
        model.store.addOutputLanguage(language)
        if model.spot == .outputLanguages { model.spot = nil }
    }

    func removeOutputLanguage(_ language: OutputLanguage) {
        model.store.removeOutputLanguage(language)
    }
}
