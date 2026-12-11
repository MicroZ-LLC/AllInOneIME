import Foundation

/// How Chinese is typed, as the settings say: the characters, the way of typing pinyin, the shape codes.
public extension Config {
    /// The characters Chinese is typed in: the ones picked (`chineseCharacters`), else those of the system's preferred
    /// languages (`Platform.userLanguages`, `ChineseCharacters.preferred`), read each time: a Mac whose language changes
    /// follows it.
    var typedChinese: ChineseCharacters {
        chineseCharacters ?? .preferred(from: Platform.current.userLanguages.preferred)
    }

    /// How Chinese is typed in pinyin (`pinyinScheme`): full pinyin, a Shuangpin scheme, Zhuyin, Wubi or Quick.
    var typedPinyin: PinyinScheme { PinyinScheme(setting: pinyinScheme) }

    /// The output language a sentence typed in `language` is in: Chinese in the characters typed ("zh", "zh-Hant-TW").
    func typedLanguage(_ language: Language) -> OutputLanguage { OutputLanguage(language, chinese: typedChinese) }

    /// The output language `text` is written in: Chinese by its own characters when they tell, else in the characters
    /// typed (`OutputLanguage.of`). What decides whether it is translated into an output language or is in it already.
    func writtenLanguage(of text: String) -> OutputLanguage {
        OutputLanguage.of(text, language: language(of: text), chinese: typedChinese)
    }

    /// The shape codes typed after "`" (`shapeCode`, `ShapeCode`); nil: off. Zhuyin's and Wubi's patches never have them.
    var typedShapeCode: ShapeCode? { ShapeCode(setting: shapeCode) }
}

// How the way of typing pinyin and its shape codes are read from a config file and written to it: out of `init(from:)`
// and `encode(to:)`, already long (as `decodePanel`).
extension Config {
    /// `pinyinScheme` and `shapeCode` in `c`: full pinyin for "full", and for a scheme this version doesn't know (a later
    /// one's); shape codes off for "off" and for a table the app doesn't carry (a later version's). Not errors.
    static func decodeTyping(_ c: KeyedDecodingContainer<CodingKeys>) -> (String?, String?) {
        func string(_ key: CodingKeys) -> String? { (try? c.decodeIfPresent(String.self, forKey: key)).flatMap { $0 } }
        return (PinyinScheme(setting: string(.pinyinScheme)).setting, ShapeCode(setting: string(.shapeCode))?.rawValue)
    }

    /// Only Shuangpin, Zhuyin or Wubi, and shape codes only once picked: a file from before the settings doesn't gain the keys,
    /// nor one back on full pinyin or with shape codes off.
    func encodeTyping(into c: inout KeyedEncodingContainer<CodingKeys>) throws {
        try c.encodeIfPresent(typedPinyin.setting, forKey: .pinyinScheme)
        try c.encodeIfPresent(typedShapeCode?.rawValue, forKey: .shapeCode)
    }
}

public extension Config {
    /// The names of every key a config file may hold, those it only reads (`typeOutSpeed`) too.
    static var allKeys: [String] { CodingKeys.allCases.map(\.rawValue) }

    /// Keys earlier versions wrote that this one no longer reads: saving keeps a file's unknown keys, so an upgraded
    /// user's file still holds them. Known, so the doctor doesn't report them and the Assistant refuses them as the
    /// config's own, not as unreadable; ignored otherwise. `voiceInput`: before 0.7.7 always written as true while voice
    /// input was switched off; it is `voiceInputOn` now, off until the user turns it on (`voiceInput`). `questionRounds`:
    /// before 0.7.8 the rounds of an @question conversation before it offered to go on elsewhere; there is no limit now,
    /// and the key stays among `allKeys` (a key a file may hold, as the Assistant's checks have it), never synced.
    static let retiredKeys = ["voiceInput", "questionRounds"]
}
