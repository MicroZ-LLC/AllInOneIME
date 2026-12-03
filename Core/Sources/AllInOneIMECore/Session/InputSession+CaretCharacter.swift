import Foundation

extension InputSession {
    /// What `.` `,` `:` read of the field: the selection's range and the character before the caret (one substring call:
    /// never the text around it, which a field that tells no length reads in many calls, each a wait on a slow app);
    /// only the caret's range in a terminal or password manager, where the field's text stays in the app.
    func digitPunctuationWants(for key: KeyEvent, context: FieldContext) -> FieldContext.Parts {
        guard composer.input == .language(.chinese), !composer.isComposing,
              [".", ",", ":"].contains(key.printableText ?? ""), !(context.field ?? field).secure else { return [] }
        return (context.field ?? field).textStaysHere ? [.selectedRange] : [.selectedRange, .beforeCaret]
    }

    /// What the magic key `trigger` reads of the field around the caret, where its text doesn't stay here: the character
    /// before it once the user typed straight in (as "@" right after a word); for one that may be Chinese punctuation, that
    /// character whoever typed it, and where the selection is (one call: never the text), which wins over what was typed
    /// or put in (`characterBeforePunctuationTrigger`).
    func triggerCaretWants(_ trigger: String) -> FieldContext.Parts {
        if composer.triggerMayBePunctuation(trigger) { return [.beforeCaret, .selectedRange] }
        return lastTyped.character != nil ? [.beforeCaret] : []
    }

    /// `key` answered with `response`: what it typed or the input method put in with it is the last typed
    /// (`LastTyped.answered`), unless a snippet's caret went back into it (its `{cursor}`): nothing of the character
    /// before the caret is known then.
    func lastTypedAnswered(_ key: KeyEvent, _ response: Composer.Response) {
        let inserted = response.effects.compactMap { if case let .commit(text) = $0 { intoField(text) } else { nil } }.last
        lastTyped.answered(key, passedOn: !response.handled, inserted: inserted, at: ProcessInfo.processInfo.systemUptime)
        if response.effects.contains(where: { if case .moveCaret = $0 { true } else { false } }) { lastTyped.forget() }
    }

    /// The character before the caret for the key being handled: digit punctuation and a magic key that may be Chinese
    /// punctuation (! $ ^, `Composer.triggerMayBePunctuation`) read the field's own character first; the default @ and
    /// the other magic keys keep the typed-word rule.
    func characterBeforeCaret() -> Character? {
        keyContext.flatMap { characterBeforeCaret(in: $0, key: keyBeingHandled) }
    }

    /// The character before the caret where `key`, digit punctuation or the magic key, is typed (nil: none, or not
    /// known). A magic key that may be Chinese punctuation goes by the field's own character there
    /// (`characterBeforePunctuationTrigger`); the default @ and the other magic keys by what the user typed straight into
    /// the field, as the field confirms it.
    func characterBeforeCaret(in context: FieldContext, key: KeyEvent?) -> Character? {
        if [".", ",", ":"].contains(key?.printableText ?? "") {
            return characterBeforeDigitPunctuation(in: context)
        }
        if let typed = key?.printableText, composer.triggerMayBePunctuation(typed) {
            return characterBeforePunctuationTrigger(in: context)
        }
        guard let typed = remembered(lastTyped.character) else { return nil }
        guard !(context.field ?? field).textStaysHere, context.read.contains(.beforeCaret) else { return typed }
        switch context.beforeCaret {
        case .unknown: return typed
        case .nothing: return nil
        case let .text(before): return before == String(typed) ? typed : nil
        }
    }

    /// What is before the caret for a magic key that may be Chinese punctuation (`Composer.triggerMayBePunctuation`):
    /// what the field says, whoever typed it (nothing there: a sentence's start, or a selection the command works on);
    /// where it says nothing (not read, a terminal, a password manager), what the user typed there, as for @, else
    /// Chinese the input method put in last (`LastTyped.insertedCharacter`: only Chinese, so Latin it put in, pinyin as
    /// typed, opens the list as before rather than counting as a word). Neither where the field tells a selection: the
    /// command works on it.
    private func characterBeforePunctuationTrigger(in context: FieldContext) -> Character? {
        guard !(context.field ?? field).textStaysHere, context.read.contains(.beforeCaret) else {
            return rememberedBeforeTrigger(in: context)
        }
        switch context.beforeCaret {
        case .unknown: return rememberedBeforeTrigger(in: context)
        case .nothing: return nil
        case let .text(before): return before.last
        }
    }

    /// The character before the caret as the session knows it, where the field doesn't tell it: what the user typed
    /// there, else Chinese the input method put in last; nothing where the field tells a selection (made where the input
    /// method didn't see it: a shortcut the app's menu took).
    private func rememberedBeforeTrigger(in context: FieldContext) -> Character? {
        if context.selectedRange?.isEmpty == false { return nil }
        return remembered(lastTyped.character)
            ?? remembered(lastTyped.insertedCharacter).flatMap { Composer.endsChinese($0) ? $0 : nil }
    }

    private func characterBeforeDigitPunctuation(in context: FieldContext) -> Character? {
        if context.selectedRange?.isEmpty == false { return nil }
        if context.read.contains(.beforeCaret), context.beforeCaret == .nothing { return nil }
        if !(context.field ?? field).textStaysHere, context.read.contains(.text), let text = context.text {
            return text.before.last
        }
        if !(context.field ?? field).textStaysHere, case let .text(before) = context.beforeCaret,
           context.read.contains(.beforeCaret) { return before.last }
        return remembered(lastTyped.fieldCharacter)
    }

    private func remembered(_ character: Character?) -> Character? {
        guard let character, !caretMayHaveMoved(within: ProcessInfo.processInfo.systemUptime - lastTyped.time) else { return nil }
        return character
    }
}
