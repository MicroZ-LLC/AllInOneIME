import Foundation
@testable import AllInOneIMECore
import Testing

/// Clipboard history's text preview (`ClipboardTextPreview`), beyond the acceptance tests: whether a row has one agrees
/// with what the row really shows (`InputSession.clipboardRowText`), the spaces, tabs and control characters it shows
/// as spaces too, and a long line is told apart without being copied.
struct ClipboardTextPreviewTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Row text of `text` as the panel shows it.
    private static func row(_ text: String) -> String {
        InputSession.clipboardRowText(.text(text, copiedAt: now), now: now, passesPasteKey: true, in: InterfaceWords(language: "en")).text
    }

    @Test func aPreviewExactlyWhereTheRowDoesntShowTheWholeText() {
        let whole = ["short copy", "  indented", "tab\tinside", "trailing  \n\n", "\u{7}bell first", "last bell\u{7}",
                     "\r\n\r\n  after blank lines  \r\n", String(repeating: "x", count: 80), "a\u{0}b", "line\u{2028}"]
        for text in whole {
            #expect(!ClipboardTextPreview.applies(fullText: text, rowText: Self.row(text), truncated: false), "\(text.debugDescription)")
        }
        let partly = ["first\nsecond", "first\r\n\r\n  second", String(repeating: "x", count: 81), "one\u{2028}two",
                      String(repeating: "word ", count: 30), "first\n\u{7}"]
        for text in partly {
            #expect(ClipboardTextPreview.applies(fullText: text, rowText: Self.row(text), truncated: false), "\(text.debugDescription)")
        }
    }

    @Test func aRowDrawnCutShortHasOneWhateverItsText() {
        #expect(ClipboardTextPreview.applies(fullText: "short copy", rowText: "short copy", truncated: true))
        #expect(!ClipboardTextPreview.applies(fullText: " \n\t", rowText: "", truncated: true), "nothing to show")
    }

    @Test func aLongLineIsToldApartFromItsRow() {
        let long = String(repeating: "made up words ", count: 8_000)
        #expect(ClipboardTextPreview.applies(fullText: long, rowText: Self.row(long), truncated: false))
        #expect(ClipboardTextPreview.lineCount(long) == 1)
        #expect(ClipboardTextPreview.body(long) == long.trimmingCharacters(in: .whitespaces))
    }

    @Test func everyKindOfLineBreakPartsTheLines() {
        let text = "a\u{2028}b\u{0085}c\u{2029}d\u{0B}e\u{0C}f"
        #expect(ClipboardTextPreview.body(text) == "a\nb\nc\nd\ne\nf")
        #expect(ClipboardTextPreview.lineCount(text) == 6)
    }

    @Test func theFooterSaysOneInTheSingular() {
        #expect(ClipboardTextPreview.footer(lines: 2, hidden: 0, characters: 12, cut: false, language: "en") == "2 lines · 12 chars")
        #expect(ClipboardTextPreview.footer(lines: 1, hidden: 0, characters: 1, cut: true, language: "en") == "Not all shown · 1 char")
    }
}
