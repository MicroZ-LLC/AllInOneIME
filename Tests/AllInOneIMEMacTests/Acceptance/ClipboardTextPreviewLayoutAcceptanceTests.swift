import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Testing

/// Clipboard text uses the same row preference and gap as the existing image preview.
struct ClipboardTextPreviewLayoutAcceptanceTests {
    typealias Layout = TextPreviewLayout

    @Test func pointerAndKeyboardChooseOneEligibleRowAcrossImagesAndText() {
        let text = "first\nsecond"
        let images: Set<Int> = [0]
        let texts: Set<Int> = [2, 3]
        let applies = { (index: Int) in
            images.contains(index) || (texts.contains(index)
                && ClipboardTextPreview.applies(fullText: text, rowText: "first", truncated: false))
        }
        #expect(ImagePreviewLayout.row(hovered: 2, chosen: 0, isImage: applies) == 2)
        #expect(ImagePreviewLayout.row(hovered: 1, chosen: 3, isImage: applies) == 3)
        #expect(ImagePreviewLayout.row(hovered: nil, chosen: 0, isImage: applies) == 0)
        #expect(ImagePreviewLayout.row(hovered: 1, chosen: 1, isImage: applies) == nil)
        #expect(ImagePreviewLayout.row(hovered: nil, chosen: nil, isImage: applies) == nil)
    }

    @MainActor @Test func fitKeepsShortTextAndCapsWrappedLines() {
        #expect(Layout.maxWidth == 340 && Layout.minWidth == 160 && Layout.maxLines == 12)
        let font = NSFont.systemFont(ofSize: 13)
        let short = "A small invented note."
        let whole = Layout.fit(short, width: 340, font: font)
        #expect(whole.text == short && !whole.cut && whole.hiddenLines == 0)
        #expect(whole.lines >= 1 && whole.lines <= Layout.maxLines)

        let paragraph = String(repeating: "invented phrase ", count: 300)
        let wide = Layout.fit(paragraph, width: 340, font: font)
        let narrow = Layout.fit(paragraph, width: 160, font: font)
        #expect(paragraph.hasPrefix(wide.text) && paragraph.hasPrefix(narrow.text))
        #expect(wide.cut && narrow.cut && wide.hiddenLines == 0 && narrow.hiddenLines == 0)
        #expect(wide.lines <= Layout.maxLines && narrow.lines <= Layout.maxLines)
        #expect(narrow.text.count < wide.text.count, "narrower text wraps earlier")
    }

    @MainActor @Test func fitCountsWholeLogicalLinesHiddenByTheTwelveDrawnLineLimit() {
        let font = NSFont.systemFont(ofSize: 13)
        let body = (1...20).map { "line \($0)" }.joined(separator: "\n")
        let fitted = Layout.fit(body, width: 340, font: font)
        #expect(body.hasPrefix(fitted.text) && fitted.cut)
        #expect(fitted.lines == Layout.maxLines)
        #expect(fitted.hiddenLines == 8)
        #expect(ClipboardTextPreview.footer(lines: 20, hidden: fitted.hiddenLines,
                                            characters: body.count, cut: fitted.cut, language: "en")
                == "8 more lines not shown · 20 in all")
    }

    @MainActor @Test func aHundredThousandCharacterCopyFitsFromABoundedPrefix() {
        let body = String(repeating: "made up text ", count: 8_000)
        let fitted = Layout.fit(body, width: 160, font: NSFont.systemFont(ofSize: 13))
        #expect(body.count >= 100_000)
        #expect(body.hasPrefix(fitted.text) && fitted.cut)
        #expect(fitted.text.count < 10_000)
        #expect(fitted.lines <= Layout.maxLines)
    }

    @Test func previewPrefersTheRightAndNarrowsThereBeforeUsingTheLeft() throws {
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 700)
        let size: (CGFloat) -> CGSize = { CGSize(width: min($0, 300), height: 180) }
        let fullPanel = CGRect(x: 100, y: 250, width: 300, height: 200)
        let full = try #require(Layout.frame(panel: fullPanel, rowTop: 430, visible: visible, size: size))
        #expect(full.minX == fullPanel.maxX + ImagePreviewLayout.gap)
        #expect(full.width == 300 && full.maxY == 430)
        #expect(!full.intersects(fullPanel) && visible.contains(full))

        let narrowPanel = CGRect(x: 600, y: 250, width: 200, height: 200)
        let narrow = try #require(Layout.frame(panel: narrowPanel, rowTop: 430, visible: visible, size: size))
        #expect(narrow.minX == narrowPanel.maxX + ImagePreviewLayout.gap)
        #expect(narrow.width == visible.maxX - narrow.minX)
        #expect(narrow.width >= Layout.minWidth && narrow.width <= Layout.maxWidth)

        let leftPanel = CGRect(x: 820, y: 250, width: 170, height: 200)
        let left = try #require(Layout.frame(panel: leftPanel, rowTop: 430, visible: visible, size: size))
        #expect(left.maxX == leftPanel.minX - ImagePreviewLayout.gap)
        #expect(left.width == 300 && visible.contains(left))
    }

    @Test func previewStaysVisibleAndNeverOverlapsThePanel() throws {
        let visible = CGRect(x: 0, y: 40, width: 1000, height: 660)
        let size: (CGFloat) -> CGSize = { CGSize(width: min($0, 300), height: 180) }
        let panel = CGRect(x: 100, y: 40, width: 300, height: 120)
        let low = try #require(Layout.frame(panel: panel, rowTop: 150, visible: visible, size: size))
        #expect(low.minY == visible.minY && visible.contains(low) && !low.intersects(panel))
        let high = try #require(Layout.frame(panel: panel, rowTop: 740, visible: visible, size: size))
        #expect(high.maxY == visible.maxY && visible.contains(high))

        let tooWide = CGRect(x: 120, y: 250, width: 780, height: 200)
        #expect(Layout.frame(panel: tooWide, rowTop: 430, visible: visible, size: size) == nil)
        let tooTall: (CGFloat) -> CGSize = { CGSize(width: min($0, 300), height: 700) }
        #expect(Layout.frame(panel: panel, rowTop: 150, visible: visible, size: tooTall) == nil)
    }
}
