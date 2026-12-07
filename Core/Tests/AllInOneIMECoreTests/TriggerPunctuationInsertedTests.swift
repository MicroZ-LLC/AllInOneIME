import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Where the field can't tell the character before the caret, a magic key that may be Chinese punctuation (! $ ^) goes by
// Chinese the input method put in last (`LastTyped.insertedCharacter`). Two things leave that character unknown, so the
// command list opens: a snippet's caret moved back into what it put in (its `{cursor}`), and a selection the field tells
// (the command works on it). Regressions for the review of that change, typed in the acceptance tests' field
// (`TriggerPunctuationAfterOwnCommitAcceptanceTests.Rig`), not among them.
@Suite(.serialized)
struct TriggerPunctuationInsertedTests {
    typealias Rig = TriggerPunctuationAfterOwnCommitAcceptanceTests.Rig
    typealias Field = TriggerPunctuationAfterOwnCommitAcceptanceTests.Field
    typealias Base = TriggerPunctuationAcceptanceTests

    /// The fields that tell no character before the caret, as a shell reads them with each key.
    static let silent: [Field] = [.terminal, .unreadable, .caretOnly]

    // MARK: - A snippet's caret

    /// "!sig", Return: the snippet "{cursor} —— 张三" goes in and the caret back to its start; then ! opens the list (the
    /// caret is at the start, not after 张三), nothing more put in.
    @Test(arguments: silent)
    func afterASnippetsCaretMovedBackTheMagicKeyOpensTheList(field: Field) throws {
        let rig = Rig(field, trigger: "!")
        rig.world.config.customCommands = [CustomCommand(name: "sig", type: .snippet, text: "{cursor} —— 张三")]
        rig.magicKey()
        rig.type("sig")
        rig.press(FakeHost.enter)
        #expect(rig.document == " —— 张三" && rig.idle, "\(field): \(rig.state)")
        #expect(rig.host.outputs.contains(.moveCaret(back: 6, after: " —— 张三")), "\(field): \(rig.host.outputs.suffix(4))")
        rig.host.caretOffset = 0  // where the field put its caret
        rig.magicKey()
        #expect(rig.listOpen && rig.document == " —— 张三", "\(field) |—— 张三 !: \(rig.state)")
    }

    /// The same snippet without `{cursor}` ("—— 张三"): the caret stays after 张三, so ! there is ！.
    @Test(arguments: silent)
    func afterASnippetWithoutACursorTheMagicKeyIsThePunctuation(field: Field) {
        let rig = Rig(field, trigger: "!")
        rig.world.config.customCommands = [CustomCommand(name: "sig", type: .snippet, text: "—— 张三")]
        rig.magicKey()
        rig.type("sig")
        rig.press(FakeHost.enter)
        #expect(rig.document == "—— 张三" && rig.idle, "\(field): \(rig.state)")
        rig.magicKey()
        #expect(rig.document == "—— 张三！" && rig.idle, "\(field) —— 张三!: \(rig.state)")
    }

    // MARK: - A selection

    /// What a field that tells its caret and selection but never the character before the caret (`.unknown`) says with
    /// `key`, as the Mac reads it: only what the session asks for (`InputSession.fieldWants`), `selected` (UTF-16) of
    /// `document` selected.
    static func told(_ key: KeyEvent, in rig: Rig, selected: Range<Int>) -> FieldContext {
        let text = (rig.document as NSString).substring(with: NSRange(location: selected.lowerBound, length: selected.count))
        var told = FieldContext()
        while true {
            let missing = rig.host.session.fieldWants(for: key, given: told).subtracting(told.read)
            if missing.isEmpty { return told }
            told.read.formUnion(missing)
            if missing.contains(.selectedRange) { told.selectedRange = selected }
            if missing.contains(.selection) { told.selection = Composer.Selection(text: text, range: selected) }
            if missing.contains(.passwordField) { told.field = FieldInfo(app: rig.host.app) }
        }
    }

    /// 你好 put in, then selected where the input method didn't see it (a shortcut the app's menu took), in a field that
    /// tells no character before the caret: ! $ ^ open the list on the selection, nothing typed over it.
    @Test(arguments: Base.punctuationTriggers)
    func aSelectionWinsOverChineseTheInputMethodPutIn(trigger: String) {
        let rig = Rig(.unreadable, trigger: trigger)
        rig.pinyin("nihao")
        #expect(rig.document == "你好", "\(rig.state)")
        let key = Base.key(trigger)
        let told = Self.told(key, in: rig, selected: 0..<2)
        #expect(told.read.contains(.selectedRange), "where the selection is is read with the key: \(told.read)")
        rig.host.selection = 0..<2
        rig.host.press(key, with: told)
        #expect(rig.listOpen && rig.document == "你好", "你好 selected, \(trigger): \(rig.state)")
        #expect(rig.host.composer.selection?.text == "你好", "the command works on the selection: \(rig.state)")
    }

    /// The same, the field telling everything but the character before the caret with the key: the list opens.
    @Test(arguments: Base.punctuationTriggers)
    func aSelectionToldWithTheKeyOpensTheList(trigger: String) {
        let rig = Rig(.unreadable, trigger: trigger)
        rig.pinyin("nihao")
        let told = FieldContext(read: [.secure, .selectedRange, .beforeCaret], selectedRange: 0..<2, beforeCaret: .unknown)
        rig.host.selection = 0..<2
        rig.host.press(Base.key(trigger), with: told)
        #expect(rig.listOpen && rig.document == "你好", "你好 selected, \(trigger): \(rig.state)")
    }

    /// Nothing selected (the caret alone, after 你好): ！ as before, the caret's range read with the key.
    @Test func noSelectionKeepsThePunctuation() {
        let rig = Rig(.unreadable, trigger: "!")
        rig.pinyin("nihao")
        let key = Base.key("!")
        let told = Self.told(key, in: rig, selected: 2..<2)
        rig.host.press(key, with: told)
        #expect(rig.document == "你好！" && rig.idle, "\(rig.state)")
    }

    /// Where the field's text stays here (a terminal), neither the character before the caret nor the selection is read
    /// for the magic key: no read there costs more than before.
    @Test func aTerminalReadsNothingMoreForTheMagicKey() {
        let rig = Rig(.terminal, trigger: "!")
        rig.pinyin("nihao")
        let wants = rig.host.session.fieldWants(for: Base.key("!"), given: FieldContext(read: [.secure]))
        #expect(!wants.contains(.selectedRange) && !wants.contains(.beforeCaret), "\(wants)")
    }
}
