import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// A magic key pinyin types as Chinese punctuation (! $ ^) right after Chinese is that punctuation (owner, 2026-12-02):
/// what counts as Chinese before the caret, and where the rule doesn't apply (English input). The behaviour itself is
/// TriggerPunctuationAcceptanceTests'.
struct TriggerPunctuationTests {
    /// Chinese text ends with a CJK character, kana, CJK or full-width punctuation, or the Chinese punctuation pinyin types
    /// outside those blocks; nothing else does.
    @Test func whatEndsChineseText() {
        for c: Character in ["好", "あ", "カ", "，", "。", "、", "！", "（", "》", "】", "“", "”", "‘", "’", "…", "—", "·", "¥", "￥"] {
            #expect(Composer.endsChinese(c), "\(c)")
        }
        for c: Character in ["a", "Z", "3", ".", "_", "-", " ", "\u{3000}", "\n", "\t", "!", "@", "é", "한", "😀"] {
            #expect(!Composer.endsChinese(c), "\(c)")
        }
    }

    /// After the ideographic space (U+3000, in the CJK block) the magic key opens the list, as after any space:
    /// "你好　!" is a command, "你好!" punctuation.
    @Test(arguments: ["!", "$", "^"])
    func afterAnIdeographicSpaceTheMagicKeyOpensTheList(_ trigger: String) {
        let composer = Composer(engine: FakeEngine(), actionKey: .enter)
        composer.commands = Command.builtins
        composer.commandTrigger = trigger
        composer.setInputMode(.chinese)
        composer.characterBeforeCaret = { "\u{3000}" }
        #expect(!composer.triggerIsChinesePunctuation() && !composer.triggerOpensNoList(after: "\u{3000}", trigger: trigger))
        #expect(composer.triggerOpensNoList(after: "好", trigger: trigger))
        #expect(composer.handleKeyDown(k(trigger)).handled && composer.draft == trigger && !composer.paletteMatches.isEmpty,
                "\(trigger) after U+3000")
    }

    /// In English input the magic key opens the list after Chinese as before: rime-ice's punctuation isn't typed there.
    @Test(arguments: ["!", "$", "^"])
    func inEnglishInputTheMagicKeyStillOpensTheListAfterChinese(_ trigger: String) {
        let composer = Composer(engine: FakeEngine(), actionKey: .enter)
        composer.commands = Command.builtins
        composer.commandTrigger = trigger
        composer.characterBeforeCaret = { "好" }
        composer.setInputMode(.english)
        #expect(!composer.triggerMayBePunctuation(trigger))
        #expect(composer.handleKeyDown(k(trigger)).handled && composer.draft == trigger && !composer.paletteMatches.isEmpty,
                "\(trigger) after 好 in English input")
    }

    /// Only ! $ ^, and only as the one-symbol magic key, may be punctuation; @ and the others never are.
    @Test func onlyPunctuationTriggersMayBePunctuation() {
        let composer = Composer(engine: FakeEngine(), actionKey: .enter)
        composer.setInputMode(.chinese)
        for trigger in Config.commandTriggers + ["|"] {
            #expect(composer.triggerMayBePunctuation(trigger) == ["!", "$", "^"].contains(trigger), "\(trigger)")
        }
        #expect(!composer.triggerMayBePunctuation("!!") && !composer.triggerMayBePunctuation(""))
        #expect(composer.triggerOpensNoList(after: "好", trigger: "!") && !composer.triggerOpensNoList(after: "好", trigger: "@"))
        #expect(composer.triggerOpensNoList(after: "a", trigger: "@") && !composer.triggerOpensNoList(after: " ", trigger: "!"))
    }
}
