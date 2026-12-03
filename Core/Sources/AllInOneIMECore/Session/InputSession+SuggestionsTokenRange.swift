import Foundation

extension InputSession {
    /// Whether a row may take the token's place here (0.6.7.1 §1): the field reported where its selection is with the last
    /// key, and it isn't a terminal's (one never tells where its text is).
    var suggestionsReplace: Bool { suggesting.ranges && !terminal }

    /// Where the token is in the field (UTF-16), by the selection it reported with the last key, before the key had it:
    /// Tab's, Return's (the token as it is: its characters right before the caret, up to the selection's end), or for a
    /// click, the key before's, where the token started then (`SuggestionsField.tokenStart`). A word Code holds as marked
    /// text is among them, as the field counts it (its caret at the end of it). Nil: it reports none, where the token is
    /// isn't known (a key put in more than the token gained), or Tab's or Return's selection isn't right after where the
    /// token started by the keys before (the caret moved by something the input method doesn't see), or the token is
    /// longer than the text before the caret (a key the session had and the field didn't: never a range starting before
    /// the field's text).
    func suggestionsTokenRange() -> Range<Int>? {
        guard suggestionsReplace, let selected = suggesting.selected else { return nil }
        let length = suggesting.token.utf16.count
        guard suggesting.token == suggesting.selectedToken else {
            return suggesting.tokenStart.flatMap { $0 >= 0 ? $0..<($0 + length) : nil }
        }
        let start = selected.lowerBound - length
        guard start >= 0, suggesting.tokenStart.map({ $0 == start }) ?? true else { return nil }
        return start..<selected.upperBound
    }

    /// Why `row` put nothing in (`suggestionsInsert`: it never does so silently), for the log: lengths and what the field
    /// told, never the token. A row that takes the token's place where the field's selection says it can't be there (the
    /// token longer than the text before the caret: the session had a key the field didn't), or doesn't say where it is,
    /// puts in the rest of its next template that starts with the token, at the caret: nothing where it has none.
    func suggestionsNothingPutIn(_ row: SuggestionRow) -> String {
        guard row.replaces else { return "all of it was typed already" }
        guard suggestionsReplace, let selected = suggesting.selected else {
            return terminal ? "a terminal tells nothing of where its text is, and no template follows the token"
                : "the field told no selection with the key, and no template follows the token"
        }
        let length = suggesting.token.utf16.count
        if suggesting.token == suggesting.selectedToken, selected.lowerBound < length {
            return "the token (\(length) characters) is longer than the text before the caret (\(selected.lowerBound)): "
                + "a key the field didn't get? Nothing put in its place"
        }
        return "where the token is in the field isn't known (the caret moved, or a key put in more than the token gained)"
    }
}
