import Foundation

/// What the command trigger (`Config.commandTrigger`) can be.
extension Config {
    /// Whether `value` can be the command trigger (`commandTriggerProblem`).
    public static func validCommandTrigger(_ value: String) -> Bool { commandTriggerProblem(value) == nil }

    /// Why `value` can't be the command trigger; nil when it can. It opens the command list at the start (nothing before the
    /// caret on its line: `Composer.magicKeyAtStart`), goes in as the key it is anywhere else, and as itself when no
    /// command follows: one ASCII symbol, and not one typing needs there (`typingSymbols`).
    public static func commandTriggerProblem(_ value: String) -> CommandTriggerProblem? {
        guard value.unicodeScalars.count == 1, let scalar = value.unicodeScalars.first, (33...126).contains(scalar.value),
              !CharacterSet.alphanumerics.contains(scalar) else { return .notASymbol }
        return typingSymbols.contains(Character(value)) ? .typingSymbol(value) : nil
    }

    /// The ASCII symbols typing needs, which the command trigger would take from it: pinyin's (rime-ice's): ' between
    /// syllables, ` its lookup key (`speller/alphabet`, `key_binder/search`), - and = turning the candidates' pages,
    /// [ and ] picking a word's first or last character (`key_binder`), , . : held after a digit
    /// (`punctuator/digit_separators`); and every symbol its punctuation types as Chinese (`punctuator/half_shape`:
    /// ，。；：？“”‘’、（）《》【】「」 —— ·) but those the magic key may be all the same (`punctuationTriggers`), and /. What
    /// is left can be the command trigger. The macOS shell's Rime tests (CommandTriggerSymbolsTests) check them against
    /// rime-ice as it is deployed.
    public static let typingSymbols: Set<Character> = [
        "'", "`", "-", "=", "[", "]", ",", ".", ":", ";", "/", "\\", "?", "\"", "(", ")", "<", ">", "{", "}", "_",
    ]

    /// The symbols pinyin's punctuation types as Chinese that the magic key may be all the same, as the Mac keyboard's
    /// number row offers them (owner, 2026-12-01): ! (！), $ (¥) and ^ (……); rime-ice types ~ @ # % & * + as themselves.
    /// As the magic key, with nothing composed, it opens the list at the start, as any magic key (with nothing before the
    /// caret on its line, or where nothing is known of it: a terminal after a click); anywhere else it is the
    /// punctuation, in Chinese input (owner, 2026-12-03: `Composer.magicKeyAtStart`), "你好！", "hello！". Typed while pinyin
    /// is composed, it is the punctuation as before.
    public static let punctuationTriggers: Set<Character> = ["!", "$", "^"]

    /// The symbols the magic key is picked from (Settings' row of keys; what a refused value says works), left to right
    /// as the Mac keyboard's number row has them, typed with Shift: ~ ! @ # $ % ^ & * + (owner, 2026-12-01). One more can
    /// be the command trigger, kept for the config files that have it: | (offered before 0.7.7).
    public static let commandTriggers = ["~", "!", "@", "#", "$", "%", "^", "&", "*", "+"]

    /// Why `value` can't be chosen as the magic key where it is picked from `commandTriggers` only (Settings → Common's
    /// "Say what to change", `AIConfig`: owner, 2026-12-02); nil when it can. What `commandTriggerProblem` refuses, and |
    /// too: kept where a config has it, never chosen anew.
    public static func offeredCommandTriggerProblem(_ value: String) -> CommandTriggerProblem? {
        if let problem = commandTriggerProblem(value) { return problem }
        return commandTriggers.contains(value) ? nil : .notOffered(value)
    }

    /// Why a command trigger is refused (`commandTriggerProblem`), as Settings says it.
    public enum CommandTriggerProblem: Error, Equatable, LocalizedError {
        /// Not one ASCII symbol: a letter, a digit, a space, nothing, several characters, or another script's.
        case notASymbol
        /// A symbol typing needs (`typingSymbols`).
        case typingSymbol(String)
        /// A symbol that works where a config has it, but isn't offered any more (|: `offeredCommandTriggerProblem`).
        case notOffered(String)

        public var errorDescription: String? { message(language: UIText.language) }

        /// What Settings says, in `language`, with the symbols that work.
        public func message(language: String) -> String {
            let t = InterfaceWords(language: language), these = Config.commandTriggers.joined(separator: " ")
            switch self {
            case .notASymbol:
                return t.tr("魔法键只能是一个符号，不能是字母、数字或空格。可以用：\(these)",
                            "The magic key must be one symbol, not a letter, digit or space. These work: \(these)")
            case let .typingSymbol(symbol):
                return t.tr("\(symbol) 打字时要用（拼音或中文标点），不能用来打开命令。可以用：\(these)",
                            "\(symbol) is needed for typing (pinyin or Chinese punctuation), so it can't open commands. These work: \(these)")
            case let .notOffered(symbol):
                return t.tr("\(symbol) 不能再选作魔法键了。可以用：\(these)",
                            "\(symbol) can't be chosen as the magic key any more. These work: \(these)")
            }
        }
    }
}
