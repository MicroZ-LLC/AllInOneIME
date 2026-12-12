import Foundation

// MARK: - Text selected in a conversation with the mouse

/// Part of a message in a conversation, dragged over with the mouse on the panel (owner, 0.7.8): what the user asked, an
/// answer, a version, the original. `row`: its row in `PanelModel.rows`; `range`: the part, in Characters of the row's
/// message as drawn (`PanelModel.Row.said`); `text`: what ⌘C copies and ⇧⏎ inserts (`PanelModel.Row.copiedText`: the line
/// breaks it has, also where a row on one line draws " ↵ " for one).
public struct ChatTextSelection: Equatable, Sendable {
    public var row: Int
    public var range: Range<Int>
    public var text: String

    public init(row: Int, range: Range<Int>, text: String) {
        self.row = row
        self.range = range
        self.text = text
    }
}

/// A drag over a message selects part of it (the shell's: `SessionEvent.selectText`), the one selection there is: the
/// line's goes (`refineEditor`). ⌘C copies it ("已复制"), the panel staying; ⇧⏎ inserts it as picking an answer does; Esc
/// and ⌫ (⌥⌫ ⌘⌫ too) only take it away. Any other key takes it away and does what it does with nothing selected (typing
/// goes to the line, ⌘V pastes there, ⌘A selects the line, ⇧← ⇧→ select on it, ↑↓ digits ⏎ ⌘⏎ as before; ⌘R asks a saved
/// answer again, and on another is the app's), but ⌘X, which does nothing with it, and the shortcuts that are the app's,
/// which leave it. A click takes it away too (`clearChatSelection`). An answer coming in keeps it while the part selected
/// is still what it was (`InputSession.dropStaleChatSelection`). Nothing of it is logged.
extension Composer {
    /// The text selected in the conversation with the mouse; nil: none.
    public var chatSelection: String? { isQuestionChat ? chatTextSelection?.text : nil }

    /// The part of the conversation selected with the mouse, as the panel draws it (`PanelModel.Chat.selection`).
    public var chatSelected: ChatTextSelection? { isQuestionChat ? chatTextSelection : nil }

    /// Part of a message dragged over (`ChatTextSelection`): it is the selection now, the line's gone. Nothing outside a
    /// conversation, or for nothing selected (which takes the selection away).
    public func selectChatText(row: Int, range: Range<Int>, text: String) -> [Effect] {
        guard isQuestionChat, !range.isEmpty, !text.isEmpty else { return clearChatSelection() }
        chatTextSelection = ChatTextSelection(row: row, range: range, text: text)
        refineEditor.deselect()
        return [.showPanel]
    }

    /// The text selected with the mouse taken away (a click on the panel).
    public func clearChatSelection() -> [Effect] {
        guard chatTextSelection != nil else { return [] }
        chatTextSelection = nil
        return [.showPanel]
    }

    /// A key while text is selected with the mouse (`handleChatEditingKey`): ⌘C copies it, ⇧⏎ inserts it, Esc and ⌫ take it
    /// away, ⌘X does nothing; any other key but the app's shortcuts takes it away and does what it does with nothing
    /// selected, with the same effects. Nil: nothing selected, or the app's shortcut (the selection stays).
    func chatSelectionKey(_ event: KeyEvent, modifiers: Modifiers, primary: Modifiers) -> Response? {
        guard let selected = chatTextSelection else { return nil }
        let letter = event.charactersIgnoringModifiers.lowercased(), shortcut = modifiers.contains(primary)
        if modifiers == primary, letter == "c" { return .consumed([.copy(selected.text), .notice(messages.copied)]) }
        if modifiers == primary, letter == "x" { return .consumed() }
        let isReturn = event.key == .enter || event.key == .keypadEnter
        // A shortcut that is the app's (⌘S …) leaves it as it is.
        if shortcut, !isReturn, !["a", "c", "v", "x", "z", "r"].contains(letter),
           ![.arrow(.left), .arrow(.right), .backspace].contains(event.key) {
            return nil
        }
        chatTextSelection = nil
        if isReturn, modifiers == .shift { return .consumed(insertChatText(selected.text)) }
        // ⌫ (⌥⌫ ⌘⌫ too) only takes it away, as Esc does.
        if event.key == .escape || event.key == .backspace { return .consumed([.showPanel]) }
        // The key as with nothing selected, its effects the same (M6: ⌘R on an answer just given is the app's then, as
        // without a selection), once: nothing is selected now. The highlight gone is drawn by the session
        // (`InputSession.handleKeyDownDrawingChatSelection`) where the key wouldn't show the panel anyway.
        return handleOtherKeyDown(event)
    }

    /// `text` selected in the conversation into the field, as a version picked goes in (`commitChatPick`).
    private func insertChatText(_ text: String) -> [Effect] {
        if typesResults { return finish(committing: "", selection: .replaced) + [.typeOut(text)] }
        return finish(committing: text)
    }
}
