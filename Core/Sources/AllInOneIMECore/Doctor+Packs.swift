import Foundation

extension Doctor {
    /// The input languages' packs (`Facts.packs`): each one missing, damaged or on its way, and those installed. One
    /// `outdated` (an earlier version, without what the settings pick: Quick's data, the Cangjie shape codes' table) says
    /// what waits for its newer version, and its fix downloads that (`LanguagePackLibrary.install` replaces an installed
    /// pack only with a newer one); until then that language types as before.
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
                let what = config.typedPinyin == .quick ? TypingWay.quick.name(in: t.language) : t.tr("仓颉辅助码", "Cangjie shape codes")
                out.append(Finding(area: .languagePacks, status: .warning,
                                   title: t.tr("\(name)语言包需要更新", "The \(name) language pack needs an update"),
                                   detail: t.tr("\(what)要用新版的语言包，更新以前照常打拼音", "\(what) needs its newer version; until then pinyin types as before"),
                                   fix: .downloadPack(language)))
            }
        }
        if !installed.isEmpty {
            out.append(Finding(area: .languagePacks, status: .ok,
                               title: t.tr("语言包已安装：", "Language packs installed: ") + installed.joined(separator: t.tr("、", ", "))))
        }
        return out
    }
}
