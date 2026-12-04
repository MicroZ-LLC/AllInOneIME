import Foundation

/// The magic key opens the command list only at the start (owner, 2026-12-03: "只有开始能触发 magic key，打字的时候都是还给
/// 原来字符"): with nothing before the caret on its line (an empty field, the field's start, right after a line break), and
/// where nothing is known of what is before it (a terminal after a click, a field that tells nothing and nothing typed
/// there yet), as before. Anywhere else (after a word, a digit, a space, punctuation, Chinese) it is the key it is where
/// it isn't the magic key: in Chinese input pinyin's punctuation for ! $ ^ (！ ¥ ……, `Config.punctuationTriggers`), else
/// the symbol (`hello@`, `谢谢@`, `hi @`). One rule for every magic key, the default @ and each one that can be picked; text
/// selected in the field is nothing before the caret: the command works on it.
extension Composer {
    /// Whether the magic key typed now opens the command list (`opensList(after:)`), by the character before the caret
    /// (`characterBeforeCaret`).
    func magicKeyAtStart() -> Bool { Self.opensList(after: characterBeforeCaret()) }

    /// Whether the magic key typed right after `before` opens the command list: nothing before it (nil: nothing, or
    /// nothing known) or a line break. The session reads no selection for it where it doesn't.
    public static func opensList(after before: Character?) -> Bool { before?.isNewline ?? true }

    /// `handle`, the rest of a key, with the text put in earlier during the same key (`effects`: the words said so far, put
    /// in as the key ends a recording) the text before the caret: the field, and the session's own memory of it, know of
    /// it only once the key is done. So the magic key is text after them, as after the same words put in a moment before.
    func afterPutting(_ effects: [Effect], _ handle: () -> Response) -> Response {
        let put = effects.last { if case .commit = $0 { true } else { false } }
        guard case let .commit(text)? = put, let last = text.last else { return handle() }
        let told = characterBeforeCaret
        characterBeforeCaret = { last }
        defer { characterBeforeCaret = told }
        return handle()
    }
}
