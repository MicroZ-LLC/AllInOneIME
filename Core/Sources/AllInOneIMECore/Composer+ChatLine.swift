import Foundation

// MARK: - The conversation's line, a text field

/// The next question's line in a conversation (`isQuestionChat`, `refineText`) edits as a text field does (owner, 0.7.8),
/// in every AI command and every app: a caret anywhere in it (← → a character, ⌥← ⌥→ a word, ⌘← ⌘→ Home End to the
/// start or end), a selection (⇧ with those, ⌘A all of it), ⌘C ⌘X ⌘V on it, ⌘Z ⌘⇧Z (`LineEditor`). What is typed, picked
/// from the pinyin and pasted goes at the caret, in place of the selection; ⌫ deletes the selection, ⌥⌫ the word before
/// the caret and ⌘⌫ all before it, ⌃⌫ nothing (`lineDeleteKey`: no ⌫ chord leaves the line with text). While pinyin is
/// composed, ← → still move along its candidates; the other keys convert it into the line first (as ⌘← ⌘→ do in a
/// command's draft), but ⌘Z, which only takes it away. On an empty line the plain arrows do what they did; the others do
/// nothing. Esc with a selection only removes it. ↑↓, ⏎ (the whole line), ⇧⏎, ⌘⏎, digits and Tab are as before. Every
/// one of these keys is the input method's while the panel is up (the Mac's key tap takes them before any app, its
/// Edit menu too). Text dragged over in a message (Composer+ChatSelection.swift) is the one selection: these keys act on
/// it first (`chatSelectionKey`). Nothing selected, copied or typed is logged.
extension Composer {
    /// `refineText`'s caret, in Characters; with a selection, its end that moves.
    public var refineCaret: Int { refineEditor.caret }

    /// The line's selection, in Characters of `refineText`; nil: none.
    public var refineSelection: Range<Int>? { refineEditor.selection }

    /// The line as the panel shows it: what is typed with the pinyin being composed at the caret, in the selection's place;
    /// the caret after it, and the selection (none while pinyin is composed).
    public var refineLineShown: (text: String, caret: Int, selection: Range<Int>?) {
        refineEditor.shown(composing: engineState.isComposing ? engineState.preedit : nil)
    }

    /// A key in a conversation, before any other handling (the action key's too): text selected with the mouse first, then
    /// the line's editing keys. Nil: the key goes on as before. Dictation never runs in a conversation (holding the voice
    /// key there goes back to the draft first: `startVoice`), so none of these keys is ever left to the app for it.
    func handleChatEditingKey(_ event: KeyEvent) -> Response? {
        guard isQuestionChat, typesRefine else { return nil }
        let modifiers = event.modifiers.subtracting(.capsLock), primary = Modifiers.kind(modifierRoles.primary)
        if let response = chatSelectionKey(event, modifiers: modifiers, primary: primary) { return response }
        if let response = lineMoveKey(event, modifiers: modifiers) ?? lineDeleteKey(event, modifiers: modifiers) { return response }
        // Esc with the line's selection: only the selection goes (the next Esc does what Esc does). With pinyin typed over
        // it too: the pinyin stays, at the caret, and what it would have replaced shows again.
        if event.key == .escape, refineEditor.selection != nil {
            refineEditor.deselect()
            return .consumed([.showPanel])
        }
        guard modifiers == primary || modifiers == primary.union(.shift) else { return nil }
        let response = lineShortcut(event, shift: modifiers.contains(.shift))
        if response != nil { refineError = nil }  // cleared by the next key, as at level two
        return response
    }

    /// ⌘A ⌘C ⌘X ⌘V ⌘Z ⌘⇧Z on the line (`event`, with ⇧ or not): never the app's while the conversation is up. Nil: another
    /// shortcut, the app's (⌘R too: a saved answer's re-ask, `handleHandoffKey`).
    private func lineShortcut(_ event: KeyEvent, shift: Bool) -> Response? {
        switch (event.charactersIgnoringModifiers.lowercased(), shift) {
        case ("a", false):
            let converted = convertLinePinyin()
            refineEditor.selectAll()
            highlightOverride = nil
            return .consumed(converted + [.showPanel])
        case ("c", false):
            let converted = convertLinePinyin()
            // Nothing selected: what ⌘C copies in a conversation (the row ⇧⏎ inserts), as before. The notice shows the panel.
            guard let copied = refineEditor.selectedText ?? copyableText else { return .consumed(converted + [.showPanel]) }
            return .consumed(converted + [.copy(copied), .notice(messages.copied)])
        case ("x", false):
            let converted = convertLinePinyin()
            guard let cut = refineEditor.cut() else { return .consumed(converted + [.showPanel]) }
            highlightOverride = nil
            return .consumed(converted + [.copy(cut), .notice(messages.copied)])
        case ("v", false):
            return followUpPasteKey(event) ?? .consumed()  // with where it can go on shown: nothing
        case ("z", false):
            // Pinyin being composed: only it goes.
            if let engine, engine.snapshot().isComposing {
                engine.clearComposition()
                engineState = engine.snapshot()
            } else if refineEditor.undo() {
                highlightOverride = nil
            }
            return .consumed([.showPanel])
        case ("z", true):
            let converted = convertLinePinyin()
            if refineEditor.redo() { highlightOverride = nil }
            return .consumed(converted + [.showPanel])
        default:
            return nil
        }
    }

    /// ← → (a character), ⌥← ⌥→ (a word), ⌘← ⌘→ Home End (the start or end) on the line, with ⇧ the selection with them.
    /// The plain ones on the pinyin being composed, or on an empty line, do what they did (nil); with ⇧, ⌥ or ⌘ on an
    /// empty line, nothing. Nil: no such key.
    private func lineMoveKey(_ event: KeyEvent, modifiers: Modifiers) -> Response? {
        let roles = modifierRoles, rest = modifiers.subtracting(.shift), edge = event.key == .home || event.key == .end
        guard edge || event.key == .arrow(.left) || event.key == .arrow(.right) else { return nil }
        let stride: LineEditor.Stride
        if edge, rest.isEmpty {
            stride = .line
        } else if edge {
            return nil
        } else if rest.isEmpty {
            stride = .character
        } else if rest == Modifiers.kind(roles.word) {
            stride = .word
        } else if let lineEdge = roles.lineEdge, rest == Modifiers.kind(lineEdge) {
            stride = .line
        } else {
            return nil
        }
        let composing = engine?.snapshot().isComposing ?? false
        if modifiers.isEmpty, composing || refineText.isEmpty { return nil }
        guard composing || !refineText.isEmpty else { return .consumed() }
        let converted = convertLinePinyin()
        refineEditor.move(stride, forward: event.key == .arrow(.right) || event.key == .end, extending: modifiers.contains(.shift))
        (highlightOverride, refineError) = (nil, nil)
        return .consumed(converted + [.showPanel])
    }

    /// ⌫'s chords on the line (R12): ⌥⌫ (`ModifierRoles.word`: the word before the caret) and ⌘⌫ (`lineEdge`: back to the
    /// line's start), ⇧ adding nothing to either and ⌘⌥⌫ being ⌘⌫ (`deletion`); the selection if there is one, a step of
    /// its own to undo. Any other chord (⌃⌫, with whatever else) is taken and does nothing. With text on the line none is
    /// ever the app's, nor ends the conversation, as with text selected with the mouse, where each only takes that away
    /// (`chatSelectionKey`). While pinyin is composed ⌥⌫ and ⌘⌫ take only it away (as ⌘Z does), the line as it was. On an
    /// empty line ⌥⌫ does what it did (nil: as ⌫ there, a round back), ⌘⌫ nothing, ⌃⌫ what it did. Nil: not ⌫ with a
    /// modifier but ⇧ (⇧⌫ is ⌫: `handleRefineKey`).
    private func lineDeleteKey(_ event: KeyEvent, modifiers: Modifiers) -> Response? {
        guard event.key == .backspace, !modifiers.isSubset(of: .shift) else { return nil }
        let stride = Self.deletion(by: modifiers, roles: modifierRoles)
        if let engine, engine.snapshot().isComposing {
            guard stride != nil else { return .consumed() }
            engine.clearComposition()
            engineState = engine.snapshot()
            return .consumed([.showPanel])
        }
        if refineText.isEmpty { return stride == .line ? .consumed() : nil }
        guard let stride else { return .consumed() }
        if refineEditor.deleteBackward(stride) { (highlightOverride, refineError) = (nil, nil) }
        return .consumed([.showPanel])
    }

    /// What ⌫ with `modifiers` deletes on the line: back to its start with `lineEdge`'s (⌘, with `word`'s or not), the
    /// word before the caret with `word`'s (⌥), ⇧ adding nothing; nil: another chord (⌃⌫ on the Mac), which deletes
    /// nothing.
    static func deletion(by modifiers: Modifiers, roles: ModifierRoles) -> LineEditor.Stride? {
        let rest = modifiers.subtracting(.shift), word = Modifiers.kind(roles.word)
        if let lineEdge = roles.lineEdge.map(Modifiers.kind), rest.contains(lineEdge), rest.isSubset(of: lineEdge.union(word)) {
            return .line
        }
        return rest == word ? .word : nil
    }

    /// The pinyin being composed on the line converted into it at the caret, as Space would pick it, before a key acts on
    /// the line.
    func convertLinePinyin() -> [Effect] {
        guard let engine, engine.snapshot().isComposing else { return [] }
        let effects = convertComposition(engine)
        engineState = engine.snapshot()
        return effects
    }

    /// A click on the line in a conversation at `index` of its text (`SessionEvent.placeCaret`): the caret there, nothing
    /// selected. Nil: not a conversation's line, or pinyin is composed on it (the click is the pinyin's).
    func placeLineCaret(_ index: Int) -> [Effect]? {
        guard isQuestionChat, typesRefine, !engineState.isComposing else { return nil }
        refineEditor.placeCaret(at: index)
        (highlightOverride, chatTextSelection) = (nil, nil)
        return [.showPanel]
    }
}
