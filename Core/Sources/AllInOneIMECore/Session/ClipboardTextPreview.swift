import Foundation

// Clipboard history's larger look at a text (0.7.8), as its image preview is for an image (0.7.0): a row shows only a
// text's first line, cut at 80 characters, so beside the panel the shell shows more of the text of the row pointed at or
// chosen, as the image preview's row is chosen. The session hands each text row the whole text copied
// (`PanelModel.Row.fullText`); what is shown of it, and when, is here, the same on every platform; how much fits is the
// shell's (the Mac: `TextPreviewLayout`, beside the panel as ImagePreview.swift shows an image).

/// What a clipboard text's preview shows of it, whether a row has one, and the line under it.
public enum ClipboardTextPreview {
    /// The text as the preview shows it: its lines (split at "\n", "\r\n", "\r" or any other line break, the same on every
    /// platform) joined with "\n", the blank lines at its start and end dropped and the spaces at its very end; what is
    /// inside (a line's indentation, its trailing spaces, a blank line between two) kept as copied. "": blank.
    public static func body(_ text: String) -> String {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard let first = lines.firstIndex(where: { !isBlank($0) }),
              let last = lines.lastIndex(where: { !isBlank($0) }) else { return "" }
        var kept = Array(lines[first...last])
        // Not blank: something stays.
        while kept[kept.count - 1].last?.isWhitespace == true { kept[kept.count - 1].removeLast() }
        return kept.joined(separator: "\n")
    }

    /// How many lines `body` has (0: blank).
    public static func lineCount(_ text: String) -> Int {
        let body = body(text)
        return body.isEmpty ? 0 : body.utf8.reduce(1) { $1 == UInt8(ascii: "\n") ? $0 + 1 : $0 }
    }

    /// The line under the text, in `language`: shown whole, how many lines and characters it has ("3 lines · 9 chars");
    /// cut short, what wasn't shown: the whole lines left out ("8 more lines not shown · 20 in all"), or, within its last
    /// line shown (a long paragraph), that not all of it shows and how many characters it has ("Not all shown · 123
    /// chars"). `characters`: the copied text's, as its row's comment counts them.
    public static func footer(lines: Int, hidden: Int, characters: Int, cut: Bool, language: String = UIText.language) -> String {
        let t = InterfaceWords(language: language)
        if cut, hidden > 0 {
            return hidden == 1 ? t.tr("还有 1 行没显示 · 共 \(lines) 行", "1 more line not shown · \(lines) in all")
                : t.tr("还有 \(hidden) 行没显示 · 共 \(lines) 行", "\(hidden) more lines not shown · \(lines) in all")
        }
        if cut {
            return characters == 1 ? t.tr("没有显示完 · 共 1 字", "Not all shown · 1 char")
                : t.tr("没有显示完 · 共 \(characters) 字", "Not all shown · \(characters) chars")
        }
        let count = lines == 1 ? t.tr("共 1 行", "1 line") : t.tr("共 \(lines) 行", "\(lines) lines")
        return count + " · " + (characters == 1 ? t.tr("1 字", "1 char") : t.tr("\(characters) 字", "\(characters) chars"))
    }

    /// Whether a row showing `rowText` for `fullText` has a preview: when it can't show the text in full, its body having
    /// more than one line, or its one line more than the row shows (cut short with "…", or `truncated`: the shell drew the
    /// row's text cut). Not for a blank text, nor for one the row shows whole (its spaces at either end aside).
    public static func applies(fullText: String, rowText: String, truncated: Bool) -> Bool {
        let body = body(fullText)
        guard !body.isEmpty else { return false }
        if truncated || body.utf8.contains(UInt8(ascii: "\n")) { return true }
        // The row's text is the line with each space, tab or control character as a space, trimmed: compared a character
        // at a time, no further than the row's text goes (a 100,000-character line isn't copied to say it's longer).
        var row = rowText.makeIterator()
        var line = body.drop(while: isSpace)
        while let character = line.popFirst() {
            guard let shown = row.next() else { return !isSpace(character) || !line.allSatisfy(isSpace) }
            if shown != (isSpace(character) ? " " : character) { return true }
        }
        return row.next() != nil
    }

    private static func isBlank(_ line: Substring) -> Bool { line.allSatisfy(\.isWhitespace) }

    /// Shown as a space in a row: a space, a tab, a control character.
    private static func isSpace(_ character: Character) -> Bool {
        character.isWhitespace || character.unicodeScalars.contains { $0.properties.generalCategory == .control }
    }
}

extension ClipboardHistoryField.Row {
    /// The text copied, whole, for the row's preview (`PanelModel.Row.fullText`); nil: an image's row, or how to keep a
    /// history.
    var fullText: String? {
        guard case let .text(text, _) = self else { return nil }
        return text
    }
}
