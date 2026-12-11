import Foundation
import Testing
import AllInOneIMECore
import AllInOneIMETestSupport

/// Clipboard history text preview: the full copied text travels with its row, while the short panel label stays short.
@Suite(.serialized)
struct ClipboardTextPreviewAcceptanceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func host(_ texts: [String], clipboard: ClipboardContent = .text("fresh copy")) -> FakeHost {
        let composer = Composer()
        composer.setInputMode(.english)
        let host = FakeHost(services: SessionServices(loadSettings: { .default }), composer: composer)
        host.clipboardNow = now
        host.clipboardHistory = texts.enumerated().map { index, text in
            ClipboardHistoryItem(text: text, copiedAt: now.addingTimeInterval(-Double(index + 1) * 60))
        }
        host.clipboard = clipboard
        host.keepClipboardHistory()
        host.focus()
        return host
    }

    @Test func bodyKeepsIndentationAndInnerBlankLinesWhileCleaningOnlyItsEdges() {
        let copied = " \r\n\t\r\n  first  \r\n\r\n    second  \r\n \r\n"
        #expect(ClipboardTextPreview.body(copied) == "  first  \n\n    second")
        #expect(ClipboardTextPreview.lineCount(copied) == 3)
        #expect(ClipboardTextPreview.body("\n \t\r\n") == "")
        #expect(ClipboardTextPreview.lineCount("\n \t\r\n") == 0)
        #expect(ClipboardTextPreview.body("one\rtwo\r\nthree") == "one\ntwo\nthree")
        #expect(ClipboardTextPreview.lineCount("one\rtwo\r\nthree") == 3)
    }

    @Test func footerSaysWhatWasShownAndUsesTheCopiedCharacterCount() {
        #expect(ClipboardTextPreview.footer(lines: 1, hidden: 0, characters: 1, cut: false, language: "en") == "1 line · 1 char")
        #expect(ClipboardTextPreview.footer(lines: 3, hidden: 0, characters: 9, cut: false, language: "en") == "3 lines · 9 chars")
        #expect(ClipboardTextPreview.footer(lines: 1, hidden: 0, characters: 1, cut: false, language: "zh-Hans") == "共 1 行 · 1 字")
        #expect(ClipboardTextPreview.footer(lines: 3, hidden: 0, characters: 9, cut: false, language: "zh-Hans") == "共 3 行 · 9 字")
    }

    @Test func footerDistinguishesHiddenLinesFromAParagraphCutInsideItsLastLine() {
        #expect(ClipboardTextPreview.footer(lines: 3, hidden: 1, characters: 20, cut: true, language: "en")
                == "1 more line not shown · 3 in all")
        #expect(ClipboardTextPreview.footer(lines: 20, hidden: 8, characters: 80, cut: true, language: "en")
                == "8 more lines not shown · 20 in all")
        #expect(ClipboardTextPreview.footer(lines: 3, hidden: 1, characters: 20, cut: true, language: "zh-Hans")
                == "还有 1 行没显示 · 共 3 行")
        #expect(ClipboardTextPreview.footer(lines: 1, hidden: 0, characters: 123, cut: true, language: "en")
                == "Not all shown · 123 chars")
        #expect(ClipboardTextPreview.footer(lines: 1, hidden: 0, characters: 123, cut: true, language: "zh-Hans")
                == "没有显示完 · 共 123 字")
    }

    @Test func previewAppliesOnlyWhenTheRowCannotShowTheTextInFull() {
        #expect(!ClipboardTextPreview.applies(fullText: "short copy", rowText: "short copy", truncated: false))
        #expect(!ClipboardTextPreview.applies(fullText: "\n short copy \n", rowText: "short copy", truncated: false))
        #expect(ClipboardTextPreview.applies(fullText: "first\n  second", rowText: "first", truncated: false))
        #expect(ClipboardTextPreview.applies(fullText: "a long copied phrase", rowText: "a long…", truncated: false))
        #expect(ClipboardTextPreview.applies(fullText: "a long copied phrase", rowText: "a long copied phrase", truncated: true))
        #expect(!ClipboardTextPreview.applies(fullText: "", rowText: "", truncated: false))
    }

    @Test func eachClipboardTextRowCarriesItsWholeCopyEvenWhenTheLabelIsCut() async throws {
        try await withInterfaceLanguage("en") {
            let multiline = "  heading  \n    indented detail\nend"
            let long = String(repeating: "made up words ", count: 10)
            let h = host([multiline, long, "brief"], clipboard: .text("new clipboard\nsecond line"))
            #expect(h.press(FakeHost.controlV))
            let rows = try #require(h.panel?.rows)
            #expect(rows.map(\.fullText) == ["new clipboard\nsecond line", multiline, long, "brief"])
            #expect(rows[1].text == "heading")
            #expect(rows[2].text.hasSuffix("…"))
            #expect(rows[2].fullText?.count == long.count)
            #expect(rows[3].text == "brief")
        }
    }

    @Test func fullTextFollowsTheChosenRowInACommandFilterAndMultiSelection() async throws {
        try await withInterfaceLanguage("en") {
            let first = "memo amber\n  one"
            let second = "memo blue\n  two"
            let h = host([first, second], clipboard: .text("fresh copy"))
            h.type("@note ")
            #expect(h.press(FakeHost.controlV))
            #expect(h.panel?.rows.map(\.fullText) == ["fresh copy", first, second])
            #expect(h.press(FakeHost.down))
            #expect(h.panel?.rows[h.panel?.highlighted ?? 0].fullText == first)
            #expect(h.press(FakeHost.shiftDown))
            #expect(h.panel?.rows[h.panel?.highlighted ?? 0].fullText == second)
            #expect(h.panel?.rows.filter { $0.label == "✓" }.map(\.fullText) == [first, second])

            let filtered = host([first, second], clipboard: .text("fresh copy"))
            #expect(filtered.press(FakeHost.controlV))
            filtered.type("blue")
            #expect(filtered.panel?.rows.map(\.fullText) == [second])
            #expect(filtered.panel?.highlighted == 0)
        }
    }

    @Test func imageAndPermissionRowsHaveNoTextPreviewPayload() async throws {
        try await withInterfaceLanguage("en") {
            let image = host(["older\ntext"], clipboard: .image(Data([1, 2, 3])))
            #expect(image.press(FakeHost.controlV))
            #expect(image.panel?.rows.first?.fullText == nil)
            #expect(image.panel?.rows.last?.fullText == "older\ntext")

            let denied = host([], clipboard: .text("clipboard\ncopy"))
            denied.clipboardHistoryState = .notAllowed
            #expect(denied.press(FakeHost.controlV))
            #expect(denied.panel?.rows.first?.fullText == "clipboard\ncopy")
            #expect(denied.panel?.rows.last?.fullText == nil)
        }
    }

    @Test func previewPayloadLeavesTheClipboardPanelsKeysAsTheyWere() async throws {
        try await withInterfaceLanguage("en") {
            let copy = "made up first\n  made up second"
            let chosen = host([copy])
            #expect(chosen.press(FakeHost.controlV))
            #expect(chosen.press(FakeHost.down))
            #expect(chosen.press(FakeHost.enter))
            #expect(chosen.document == copy && chosen.panel == nil)

            let filtered = host([copy])
            #expect(filtered.press(FakeHost.controlV))
            filtered.type("second")
            #expect(filtered.panel?.rows.first?.fullText == copy)
            #expect(filtered.press(FakeHost.enter))
            #expect(filtered.panel == nil && filtered.document == copy)

            let passed = host([copy])
            #expect(passed.press(FakeHost.controlV))
            passed.press(FakeHost.right)
            #expect(passed.panel == nil && passed.document.isEmpty)

            let dismissed = host([copy])
            #expect(dismissed.press(FakeHost.controlV))
            #expect(dismissed.press(FakeHost.escape))
            #expect(dismissed.panel == nil && dismissed.document.isEmpty)
        }
    }
}
