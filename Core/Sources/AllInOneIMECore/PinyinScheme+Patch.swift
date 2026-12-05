import Foundation

/// The patches of the ways typed with a schema and dictionary of their own (Zhuyin's, Wubi's, Quick's: `ownPatch`), not
/// made from rime-ice's as a Shuangpin scheme's is: `PersonalDictionaryStore` writes them (`<schema>.custom.yaml` in the
/// Rime user folder, this app's marker first, a user's own left alone), the filter of the candidates removed added last.
extension PinyinScheme {
    /// Its patch (`schemaText`: its schema), for `characters`, without the filter of the candidates removed. Zhuyin's: its
    /// characters (its own switch, `ChineseCharacters.patch`), and its translators without rime-ice's custom phrases
    /// (custom_phrase.txt beside them, in pinyin letters and Simplified characters, which its schema would find by Zhuyin's
    /// keys: "u", ㄧ, would offer 有). Wubi's: rime-ice's switch of characters added (its dictionary is in Simplified ones,
    /// `ChineseCharacters.addedSwitchPatch`), and what rime-wubi's schema takes from rime-prelude and rime-pinyin-simp,
    /// which the app hasn't, from rime-ice's data instead (`wubiFromRimeIce`). Quick's: its characters (its own switch,
    /// `ChineseCharacters.patch`: its dictionary is in Traditional ones), its reverse lookup on rime-ice's dictionary and
    /// its keys and line as Wubi's (`quickAsWubi`). All: a tap of Shift commits what is composed, converted. Not fuzzy
    /// pinyin, nor the personal dictionaries (pinyin spellings of rime-ice's dictionary), nor the shape codes: their keys
    /// aren't pinyin. Their own dictionaries learn into their own user dictionaries. Nil without the schema (nothing to
    /// patch), and for the ways that type pinyin (`isPinyin`: rime-ice's patch, made for their schema).
    func ownPatch(characters: ChineseCharacters, schemaText: String) -> String? {
        guard !isPinyin, !schemaText.isEmpty else { return nil }
        let head = FuzzyPinyin.marker + "\npatch:\n"
        if self == .zhuyin { return head + Self.zhuyinTranslators + Self.shiftCommitsText + (characters.patch(schema: schemaText) ?? "") }
        if self == .quick { return head + Self.quickAsWubi + Self.shiftCommitsText + (characters.patch(schema: schemaText) ?? "") }
        return head + Self.wubiFromRimeIce + Self.shiftCommitsText + (characters.addedSwitchPatch ?? "")
    }

    /// rime-bopomofo's translators but rime-ice's custom phrases (at the commit the Makefile pins).
    private static let zhuyinTranslators = "  # Without rime-ice's custom phrases (custom_phrase.txt: pinyin letters, which would be Zhuyin keys here).\n"
        + "  engine/translators: [ punct_translator, reverse_lookup_translator, script_translator ]\n"

    /// A tap of Shift: what is composed goes in converted, as macOS's own Zhuyin has it, not the keys typed (rime-ice's
    /// default.yaml: `Shift_L: commit_code`). The schema's map replaces default.yaml's whole: its other keys as rime-ice's.
    private static let shiftCommitsText = "  # A tap of Shift commits what is composed, converted (rime-ice's: the keys typed).\n"
        + "  ascii_composer/switch_key: { Caps_Lock: clear, Shift_L: commit_text, Shift_R: commit_text, Control_L: noop, Control_R: noop }\n"

    /// What rime-wubi's schema (at the commit the Makefile pins) takes from elsewhere, from rime-ice's data, and its keys
    /// as pinyin's are: its punctuation (`import_preset: symbols`, rime-prelude's symbols.yaml) rime-ice's (default.yaml's,
    /// as rime_ice's schema has it); "z" then pinyin looked up (its reverse lookup, `pinyin_simp`'s dictionary)
    /// in rime-ice's dictionary, the one full pinyin types from; ";" punctuation after a code too, not a delimiter. Its
    /// candidate left alone at four codes waits for a pick (`auto_select` off, as its schema has it now), as every way's
    /// does: nothing goes in by itself.
    private static let wubiFromRimeIce = """
          # rime-ice's punctuation, as with pinyin (rime-wubi's is rime-prelude's symbols.yaml, which the app hasn't).
          punctuator/import_preset: default
          # "z" then pinyin: looked up in rime-ice's dictionary (rime-wubi's: rime-pinyin-simp's, which the app hasn't).
          reverse_lookup/dictionary: rime_ice
          # ";" is punctuation after a code too, as with pinyin; a code left with one candidate waits for a pick.
          speller/delimiter: " '"
          speller/auto_select: false

        """

    /// What rime-quick's schema (at the commit the Makefile pins) takes from elsewhere, from rime-ice's data, and its keys
    /// and line as Wubi's are: "`" then pinyin looked up (its reverse lookup, rime-luna-pinyin's dictionary, which the app
    /// hasn't) in rime-ice's dictionary, and only then (its schema tags every code for the lookup too, which would mix
    /// pinyin's readings into its candidates: `a` 日 曰 啊 阿 …); the letters typed in the line (its schema writes Cangjie's
    /// radicals, 人火 for `of`); ";" punctuation after a code too, not a delimiter; a code left with one candidate (`x` 的)
    /// waits for a pick. Its punctuation is already rime-ice's (`import_preset: default`).
    private static let quickAsWubi = """
          # "`" then pinyin: looked up in rime-ice's dictionary (rime-quick's: rime-luna-pinyin's, which the app hasn't),
          # and only after "`" (rime-quick tags every code for it too, which would mix pinyin into the codes' candidates).
          reverse_lookup/dictionary: rime_ice
          reverse_lookup/prism: rime_ice
          abc_segmentor/extra_tags: []
          # The letters typed in the line, as Wubi's (rime-quick's: Cangjie's radicals).
          translator/preedit_format: []
          # ";" is punctuation after a code too, as with pinyin; a code left with one candidate waits for a pick.
          speller/delimiter: " '"
          speller/auto_select: false

        """
}
