import AllInOneIMECore
import SwiftUI

extension SettingsView {
    static func hasOptions(_ input: Input, _ config: Config) -> Bool {
        input != .language(.english) || LanguagePack.for(.english) != nil || !config.inputLanguages.contains(.chinese)
    }

    var shownInput: Input {
        model.spot?.chip ?? openChip ?? chipShown ?? model.config.inputs.first { Self.hasOptions($0, model.config) } ?? .language(.chinese)
    }

    func openLanguage(_ input: Input) {
        openChip = input
        leave(to: input == .language(.english) ? .words : .language)
    }

    func leaveRemovedLanguage() {
        if page == .language, !model.config.inputs.contains(shownInput) { leave(to: .common) }
    }

    func leaveWords() {
        guard model.config.inputLanguages.contains(.chinese) else { return leave(to: .common) }
        openLanguage(.language(.chinese))
    }

    @ViewBuilder func inputOptions(_ input: Input) -> some View {
        switch input {
        case .code:
            CodeOptions(model: model)
        case let .language(language):
            if language != .english || LanguagePack.for(language) != nil {
                languageOptions(language).disabled(personalDictionaries.isWorking)
            }
            if language == .chinese {
                BlockSection { SettingsLinkRow(title: SettingsPage.words.title, note: wordsNote) { leave(to: .words) } }
                if model.shows(.textReplacements) { TextReplacementsSection(model: model) }
            }
        }
    }

    @ViewBuilder var fuzzyPinyinRows: some View {
        BlockToggle(isOn: Binding(get: { !model.config.fuzzyPinyin.isEmpty },
                             set: { model.setFuzzyPinyin($0 ? SettingsModel.fuzzyDefaults : []) })) {
            titled(.fuzzyPinyin)
        }
        .settingsRow(.fuzzyPinyin, shown: model.spot)
        if !model.config.fuzzyPinyin.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(FuzzyPinyin.pairs) { pair in
                    Toggle(pair.label, isOn: Binding(get: { model.config.fuzzyPinyin.contains(pair.id) },
                                                     set: { model.setFuzzy(pair.id, on: $0) }))
                        .toggleStyle(.checkbox)
                        .font(.system(.body, design: .monospaced))
                }
            }
        }
        if model.fuzzyBlocked {
            Label(tr("Rime 用户目录里有你自己的 \(FuzzyPinyin.fileName)，没有改动它，模糊音和字形没有生效。",
                     "The Rime user folder has your own \(FuzzyPinyin.fileName): it was left as is, so fuzzy pinyin and the characters aren't applied."),
                  systemImage: "exclamationmark.triangle")
                .font(BlockLayout.note).foregroundStyle(Color.warningText)
        }
    }

    @ViewBuilder var wordsSections: some View {
        let typesChinese = model.config.inputLanguages.contains(.chinese)
        if typesChinese {
            PersonalDictionariesSection(model: model, dictionaries: personalDictionaries)
        }
        if SettingsSpot.englishWords.isShown(model.config) { EnglishWordsSection(model: model) }
        if typesChinese { RemovedCandidatesSection(model: model) }
    }

    private var wordsNote: String {
        SettingsPage.words.spots.filter { $0.isShown(model.config) }.map(\.title).joined(separator: tr("、", ", "))
    }
}

struct InputLinkRow: View {
    let input: Input
    let config: Config
    let open: () -> Void

    var body: some View {
        SettingsLinkRow(title: Self.title(input, config), note: Self.note(input, config), open: open)
    }

    static func title(_ input: Input, _ config: Config) -> String {
        switch input {
        case .code: return SettingsSpot.codingLanguage.title
        case let .language(language): return SessionText.inputName(language, language: UIText.language, chinese: config.typedChinese)
        }
    }

    static func note(_ input: Input, _ config: Config) -> String? {
        switch input {
        case .code: return config.codingLanguage.map { CodingLanguagePack.title(of: $0) }
        case .language(.chinese):
            let pinyin = config.typedPinyin, language = UIText.language
            return [TypingWay(pinyin).name(in: language), pinyin.isShuangpin ? pinyin.shuangpinName(in: language) : nil,
                    config.typedChinese.name(in: language)].compactMap { $0 }.joined(separator: tr("、", ", "))
        case .language(.english): return SettingsSpot.englishWords.title
        case .language: return nil
        }
    }

    static func value(_ input: Input, _ config: Config) -> String {
        if let note = note(input, config) { return note }
        switch input {
        case .language(.french):
            let layout = config.keyboardLayout(for: .french)
            return KeyboardLayouts.latin.first { $0.id == layout }?.name ?? "é è ç"
        case .language(.korean): return "g k s → 한"
        case .language(.hindi): return "namaste → नमस्ते"
        default: return ""
        }
    }
}
