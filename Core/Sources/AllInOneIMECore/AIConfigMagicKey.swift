import Foundation

// MARK: - The magic key in a sentence (owner, 2026-12-02)

extension AIConfig {
    /// The magic key (`Config.commandTrigger`) set in a sentence ("把魔法键换成 #", "use ~ as the magic key"): a row, old →
    /// new, to one of the symbols Settings' row of keys offers (`Config.commandTriggers`) and nothing else. Anything else
    /// is refused, saying what Settings says of it and the symbols that work: not one symbol (a letter, a digit, a
    /// space, several characters, a value that isn't a string), one typing needs, and | (a config that has it keeps it;
    /// it is never chosen: `Config.offeredCommandTriggerProblem`).
    static func checkCommandTrigger(_ value: JSONValue, in config: Config, text: Text) -> Row? {
        let (path, label) = (Setting.commandTrigger.path, text.label(.commandTrigger))
        func refused(_ problem: Config.CommandTriggerProblem) -> Row {
            Row(key: path, label: label, status: .refused(problem.message(language: text.language)))
        }
        // A number, a switch, a list: not one symbol either.
        guard case let .string(symbol) = value else { return refused(.notASymbol) }
        if let problem = Config.offeredCommandTriggerProblem(symbol) { return refused(problem) }
        guard symbol != config.commandTrigger else { return nil }
        return Row(key: path, label: label, old: config.commandTrigger, new: symbol, status: .change, edit: .commandTrigger(symbol))
    }
}

extension AIConfigPrompt {
    /// The magic key's line among the settings: what it is, the symbols it can be (the on-device model has them from its
    /// schema) and the one in use (an older config's | too, as it is).
    static func magicKeyLine(_ config: Config, compact: Bool) -> (part: Part, text: String) {
        let symbols = Config.commandTriggers.map { AIConfig.JSONValue.string($0).json }.joined(separator: ", ")
        return (.magicKey, "commandTrigger: the magic key, one symbol: typed at the start of a sentence, it opens the command list"
                    + (compact ? "" : " — one of \(symbols)") + " — now \(AIConfig.JSONValue.string(config.commandTrigger).json)")
    }
}

extension AIConfigFit {
    /// The magic key's names in the interface's languages, lowercased (Settings' label: `AIConfig.Text.label`), and its
    /// key in the config file.
    static let magicKeyNames = [
        "magic key", "command trigger", "魔法键", "魔法鍵", "マジックキー", "매직 키", "magische taste", "magischen taste",
        "touche magique", "tecla mágica", "tecla magica",
    ]

    /// Whether `text` names the magic key, and `text` without its names: "the magic key" is about the magic key, not
    /// about the API keys hidden from the AI (privacy's "key"). A name in Latin script as a whole phrase, its words apart
    /// or not ("magickey", "commandTrigger"), plural too; in Chinese, Japanese or Korean anywhere.
    static func magicKeyNamed(_ text: String) -> (named: Bool, rest: String) {
        var rest = text
        for name in magicKeyNames {
            let phrase = name.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: #"\s*"#)
            let pattern = name.unicodeScalars.contains { $0.value >= 0x2E80 } ? phrase : #"(?<![\p{L}\p{N}])"# + phrase + #"s?(?![\p{L}\p{N}])"#
            rest = rest.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        return (rest != text, rest)
    }
}
