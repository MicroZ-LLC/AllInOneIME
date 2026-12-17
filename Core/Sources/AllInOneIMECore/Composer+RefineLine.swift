import Foundation

// MARK: - The refine line's keys

// Moved out of Composer.swift (over the size limit) as the conversation's line became a text field (0.7.8: its caret,
// selection and undo in `refineEditor`, the keys only it has in Composer+ChatLine.swift).

extension Composer {
    /// Whether the results shown can be refined now: they are an AI request's, and all in.
    public var canRefine: Bool { phase == .choosing && refineRequest != nil }

    /// Keys while AI results can be refined (`canRefine`), or an @question conversation goes on (`isQuestionChat`: the
    /// line is the next question). A letter starts the line (pinyin through the engine, its candidates shown on a line of
    /// their own beside the results, Space and digits picking them, ↑↓ still moving among the results), in Zhuyin any
    /// key that starts a syllable (`PinyinScheme.zhuyinInitials`: 1 ㄅ, - ㄦ, as in level one); once there is
    /// one, Space, digits and punctuation are part of it, ⌫ deletes, ⇧⏎ sends it,
    /// Esc clears it. ⏎ always inserts the result selected, dropping the line. With the line empty every other key
    /// does what it did: digits pick, Space and ⏎ insert, ↑↓ Tab move, Esc and ⌫ go back, ⇧⏎ inserts as typed. While a
    /// refine runs the same keys write the next step's line (the running request goes on), except that ⇧⏎ only converts
    /// pinyin (it is sent once the results are in) and Esc goes back to the results before the running refine, as
    /// always. In a conversation ⏎ sends the line and ⇧⏎ inserts, Esc closes the panel at once whatever is typed, and
    /// Space with the line empty does nothing (`handleChatKey`, before this). Nil: the key acts
    /// as usual.
    func handleRefineKey(_ event: KeyEvent) -> Response? {
        guard typesRefine else { return nil }
        let modifiers = event.modifiers.subtracting(.capsLock)
        // A character typed with ⌥ (ą on Polish Pro, @ on a German layout) is typed as any other, as in a text field
        // (review of 0.7.8: it went back to the draft, the conversation and the line gone).
        let optionTyped = modifiers.contains(.option) && modifiers.isSubset(of: [.option, .shift]) && event.printableText != nil
        guard modifiers.isSubset(of: .shift) || optionTyped else { return nil }
        let isReturn = event.key == .enter || event.key == .keypadEnter
        // ⏎ inserts the result selected, whatever is typed (the line goes with the rest); ⇧⏎ sends the line.
        if isReturn, modifiers != .shift { return nil }
        if isRefining, event.key == .escape { return nil }
        if let engine, engine.snapshot().isComposing {
            if isReturn { return .consumed(runRefine()) }
            if event.key == .escape {
                engine.clearComposition()
                engineState = engine.snapshot()
                return .consumed([.showPanel])
            }
            // ↑↓ move among the results, as among one @'s rows: the candidates are on a line of their own, Space picks the first.
            if event.key == .arrow(.up) || event.key == .arrow(.down), modifiers.isEmpty { return nil }
            return .consumed(typeIntoRefine(event))
        }
        if refineText.isEmpty {
            // Only a letter starts one, or in Zhuyin a key that starts a syllable (its digits and punctuation too, as
            // in level one): other digits pick, Space inserts, other keys are as they were (⇧⏎ as typed). While a
            // conversation's answer comes in no digit picks (`chatPicks`): one starts the next question as a letter does.
            // In a conversation a punctuation mark or symbol starts it too ("-5 度是多少华氏"; owner's iMac 2026-12-16: it
            // went to the first round's draft, the conversation gone), the trigger character aside.
            guard let text = event.printableText, text.count == 1, let c = text.first,
                  c.isLetter || typesZhuyin && PinyinScheme.zhuyinInitials.contains(c) || chatIsAnswering && c.isNumber
                    || isQuestionChat && (c.isPunctuation || c.isSymbol) && c != triggerCharacter else { return nil }
            return .consumed(typeIntoRefine(event))
        }
        switch event.key {
        case .enter, .keypadEnter:
            return .consumed(runRefine())  // ⇧⏎; while one runs: nothing yet (the line waits for its results)
        case .escape:
            (refineText, replyState.linePasted) = ("", false)
            return .consumed([.showPanel])
        case .backspace:
            refineEditor.deleteBackward()  // the selection, else the character before the caret
            return .consumed([.showPanel])
        case .tab, .arrow(.up), .arrow(.down), .pageUp, .pageDown:
            return nil  // move the highlight
        default:
            return event.printableText == nil ? .consumed() : .consumed(typeIntoRefine(event))
        }
    }

    /// A key typed into the refine line: through the engine (pinyin, its punctuation), or as it is. Its candidates are a
    /// line of pills, a row in either layout: ← → move along it (`candidateKey`; ↑↓ are the results').
    func typeIntoRefine(_ event: KeyEvent) -> [Effect] {
        if isQuestionChat { highlightOverride = nil }  // typing goes to the next question's line (`chatHighlight`)
        var event = event
        if let engine, engineState.isComposing, !engineState.candidates.isEmpty, event.modifiers.subtracting(.capsLock).isEmpty,
           case let .send(key)? = candidateKey(event.key, engine, inARow: true) {
            event = event.replacingKey(key)
        }
        guard let engine, let key = RimeKey.map(event) else {
            if let text = event.printableText { appendRefine(text) }
            return [.showPanel]
        }
        let handled = engine.processKey(key.keycode, mask: key.mask)
        if let committed = engine.takeCommit(), !committed.isEmpty { appendRefine(committed) }
        engineState = engine.snapshot()
        if !handled, !engineState.isComposing, let text = event.printableText { appendRefine(text) }
        return [.showPanel]
    }

    /// `text` typed on the refine line, at its caret in place of its selection (`LineEditor`), as much of it as keeps the
    /// line within `refineLimit`.
    func appendRefine(_ text: String) {
        refineEditor.insert(text, as: .typing, limit: refineLimit)
    }

    /// The longest the refine line gets: `Refinement.maxInstructionLength`, a conversation's next question
    /// `QuestionChat.maxFollowUpLength`.
    var refineLimit: Int { isQuestionChat ? QuestionChat.maxFollowUpLength : Refinement.maxInstructionLength }

}
