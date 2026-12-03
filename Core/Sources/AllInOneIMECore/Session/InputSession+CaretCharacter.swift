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
    /// typed, opens the list as before rather than counting as a word).
    private func characterBeforePunctuationTrigger(in context: FieldContext) -> Character? {
        let known = remembered(lastTyped.character)
            ?? remembered(lastTyped.insertedCharacter).flatMap { Composer.endsChinese($0) ? $0 : nil }
        guard !(context.field ?? field).textStaysHere, context.read.contains(.beforeCaret) else { return known }
        switch context.beforeCaret {
        case .unknown: return known
        case .nothing: return nil
        case let .text(before): return before.last
        }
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
