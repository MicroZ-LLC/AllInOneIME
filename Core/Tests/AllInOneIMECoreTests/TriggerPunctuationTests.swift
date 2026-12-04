import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The magic key opens the command list only at the start (owner, 2026-12-03): what counts as the start, and the key
/// elsewhere as any other symbol, ! $ ^ (pinyin's punctuation) as well as the others. The behaviour in a field is
/// MagicKeyAtStartAcceptanceTests' and TriggerPunctuationAcceptanceTests'.
struct TriggerPunctuationTests {
    /// The start: nothing before the caret, nothing known of it, or a line break; anything else is not (a space, the
    /// ideographic one too, a word, Chinese, punctuation).
    @Test func whatIsTheStart() {
        #expect(Composer.opensList(after: nil))
        for c: Character in ["\n", "\r", "\r\n", "\u{2028}", "\u{2029}"] {
            #expect(Composer.opensList(after: c), "\(String(reflecting: c))")
        }
        for c: Character in ["a", "Z", "3", ".", "_", "-", " ", "\u{3000}", "\t", "!", "@", "好", "，", "…", "¥", "😀"] {
            #expect(!Composer.opensList(after: c), "\(String(reflecting: c))")
        }
    }

    /// After the ideographic space (U+3000) the magic key is the key it is, as after any space: "你好　!" is no command.
    @Test(arguments: ["!", "$", "^", "@"])
    func afterAnIdeographicSpaceTheMagicKeyIsItsKey(_ trigger: String) {
        let composer = Composer(engine: FakeEngine(), actionKey: .enter)
        composer.commands = Command.builtins
        composer.commandTrigger = trigger
        composer.setInputMode(.chinese)
        composer.characterBeforeCaret = { "\u{3000}" }
        #expect(!composer.magicKeyAtStart())
        #expect(!composer.handleKeyDown(k(trigger)).handled && composer.draft.isEmpty, "\(trigger) after U+3000")
    }

    /// In English input too: after 好 the magic key is text; after a line break, or nothing known, the list opens.
    @Test(arguments: ["!", "$", "^", "@", "~"])
    func inEnglishInputTheSameRule(_ trigger: String) {
        for (before, opens) in [("好" as Character?, false), ("a", false), ("\n", true), (nil, true)] {
            let composer = Composer(engine: FakeEngine(), actionKey: .enter)
            composer.commands = Command.builtins
            composer.commandTrigger = trigger
            composer.characterBeforeCaret = { before }
            composer.setInputMode(.english)
            let response = composer.handleKeyDown(k(trigger))
            #expect(response.handled == opens && (composer.draft == trigger) == opens && composer.paletteMatches.isEmpty != opens,
                    "\(trigger) after \(String(reflecting: before)) in English input: \(composer.draft)")
        }
    }
}
