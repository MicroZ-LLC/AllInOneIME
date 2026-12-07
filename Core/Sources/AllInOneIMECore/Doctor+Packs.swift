import Foundation

extension Doctor {
    /// The input languages' packs (`Facts.packs`): each one missing, damaged or on its way, and those installed. One
    /// `outdated` (an earlier version, without what the settings pick: Quick's data, the Cangjie shape codes' table; or one
    /// whose automatic update keeps failing, `LanguagePackAutoUpdate`) says what waits for its newer version, and its fix
    /// downloads that (`LanguagePackLibrary.install` replaces an installed pack only with a newer one); until then that
    /// language types as before.
    static func packs(_ facts: Facts, _ t: Words) -> [Finding] {
        guard let config = facts.config else { return [] }
        var out: [Finding] = [], installed: [String] = []
        for language in config.inputLanguages where LanguagePack.for(language) != nil {
            let name = language.name(in: t.language)
            switch facts.packs[language] ?? .missing {
            case .installed: installed.append(name)
            case .downloading:
                out.append(Finding(area: .languagePacks, status: .warning,
                                   title: t.tr("\(name)语言包正在下载", "The \(name) language pack is downloading")))
            case .missing:
                out.append(Finding(area: .languagePacks, status: .problem,
                                   title: t.tr("\(name)语言包没有装", "The \(name) language pack isn't installed"),
                                   detail: t.tr("装好以前打不了\(name)", "\(name) can't be typed until it is"), fix: .downloadPack(language)))
            case .damaged:
                out.append(Finding(area: .languagePacks, status: .problem,
                                   title: t.tr("\(name)语言包坏了", "The \(name) language pack is damaged"),
                                   detail: t.tr("可以重新下载", "it can be downloaded again"), fix: .downloadPack(language)))
            case .outdated:
                installed.append(name)
                // A sentence each, not one with a name put in: "Quick needs", "Cangjie shape codes need".
                let quick = TypingWay.quick.name(in: t.language)
                let cangjie = config.typedPinyin.isPinyin && config.typedShapeCode?.isPackTable == true
                let detail = config.typedPinyin == .quick
                    ? t.tr("\(quick)要用新版的中文语言包，更新以前照常打拼音",
                           "\(quick) needs a newer Chinese language pack; until then pinyin types as before")
                    : cangjie ? t.tr("仓颉辅助码要用新版的中文语言包，更新以前照常打拼音",
                                     "Cangjie shape codes need a newer Chinese language pack; until then pinyin types as before")
                    // Neither: the automatic update of its newer version keeps failing.
                    : t.tr("新版的\(name)语言包没能自动装上，装着的这个照常用",
                           "A newer \(name) language pack couldn't be installed automatically; the installed one stays in use")
                out.append(Finding(area: .languagePacks, status: .warning,
                                   title: t.tr("\(name)语言包需要更新", "The \(name) language pack needs an update"),
                                   detail: detail, fix: .downloadPack(language)))
            }
        }
        if !installed.isEmpty {
            out.append(Finding(area: .languagePacks, status: .ok,
                               title: t.tr("语言包已安装：", "Language packs installed: ") + installed.joined(separator: t.tr("、", ", "))))
        }
        return out
    }
}

extension Doctor.Facts.Pack {
    /// An installed, whole `pack`'s state for `config`: `damaged` when it lacks a file of its own its version has
    /// (`LanguagePackStore.lacksOwnFiles`: the same version downloaded again repairs it), `outdated` when it is from
    /// before a file `config` needs was its own (`LanguagePackStore.lacksFiles`: its newer version has it), or when its
    /// automatic update failed `LanguagePackAutoUpdate.failuresShown` times in a row (`autoUpdateKeepsFailing`), else
    /// `installed`.
    public static func of(_ pack: LanguagePack, in store: LanguagePackStore, for config: Config) -> Self {
        if store.lacksOwnFiles(pack) { return .damaged }
        return store.lacksFiles(pack, for: config) || store.autoUpdateKeepsFailing(pack) ? .outdated : .installed
    }
}
