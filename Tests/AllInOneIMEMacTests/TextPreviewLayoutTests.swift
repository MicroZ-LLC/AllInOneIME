import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import Testing

/// Clipboard history's text preview beside the panel (`TextPreviewLayout`; the input method's TextPreview.swift draws
/// it), beyond the acceptance tests: what of a text fits in so many wrapped lines, where it stops (at a line's end: the
/// lines after it hidden; inside one: room made for a "…"), how few characters of a large copy are laid out, and where
/// the window goes: on the panel's right as wide as it wants up to the room there, on its left only without 160 pt on
/// the right, none without room on either side. Made-up text only.
@MainActor
struct TextPreviewLayoutTests {
    typealias Layout = TextPreviewLayout

    static let font = NSFont.systemFont(ofSize: 13)

    // MARK: - What fits

    @Test func aFewShortLinesShowWholeAsWideAsTheWidestLine() {
        let body = "first made-up line\n\n    an indented one"
        let fitted = Layout.fit(body, width: 312, font: Self.font)
        #expect(fitted.text == body && !fitted.cut && fitted.hiddenLines == 0 && !fitted.ellipsis)
        #expect(fitted.lines == 3, "the blank line inside takes a line")
        #expect(fitted.size.width > 0 && fitted.size.width < 312, "as wide as the widest line, not the room")
        let one = Layout.fit("first made-up line", width: 312, font: Self.font)
        #expect(fitted.size.height > 2 * one.size.height, "three lines are taller than two of one")
    }

    @Test func stoppingAtALinesEndHidesTheLinesAfterItWithoutAnEllipsis() {
        let body = (1...15).map { "line \($0) of a made-up list" }.joined(separator: "\n")
        let fitted = Layout.fit(body, width: 312, font: Self.font)
        #expect(fitted.lines == Layout.maxLines && fitted.cut && !fitted.ellipsis)
        #expect(fitted.text == (1...12).map { "line \($0) of a made-up list" }.joined(separator: "\n"))
        #expect(fitted.hiddenLines == 3)
    }

    @Test func stoppingInsideALineMakesRoomForAnEllipsisAndCountsOnlyTheLinesNotStarted() {
        let long = String(repeating: "a made-up sentence that goes on ", count: 40)
        let body = "a title\n" + long + "\nthe line after\nand one more"
        let fitted = Layout.fit(body, width: 200, font: Self.font)
        #expect(fitted.cut && fitted.ellipsis && fitted.lines == Layout.maxLines)
        #expect(body.hasPrefix(fitted.text) && fitted.text.last?.isWhitespace == false, "no space left before the \"…\"")
        #expect(fitted.hiddenLines == 2, "the long line started shows in part: not hidden")
        #expect(fitted.size.width <= 200)
        // The last line and its "…" on one line still.
        let last = String(fitted.text.split(separator: "\n").last ?? "").split(separator: " ").suffix(3).joined(separator: " ")
        let wrapped = Layout.fit(fitted.text + "…", width: 200, font: Self.font)
        #expect(wrapped.lines == Layout.maxLines && !wrapped.cut, "\(last)…")
    }

    @Test func fewerLinesWhenAskedForFewer() {
        let body = (1...6).map { "made-up line \($0)" }.joined(separator: "\n")
        let three = Layout.fit(body, width: 312, font: Self.font, maxLines: 3)
        #expect(three.lines == 3 && three.cut && three.hiddenLines == 3)
        #expect(three.text == "made-up line 1\nmade-up line 2\nmade-up line 3")
        #expect(Layout.fit(body, width: 312, font: Self.font, maxLines: 6) == Layout.fit(body, width: 312, font: Self.font))
    }

    @Test func aLargeCopyIsLaidOutFromItsStartOnly() {
        // A hundred thousand characters with many short lines: what shows is its start, the lines after counted whole.
        let body = (1...10_000).map { "row \($0)" }.joined(separator: "\n")
        #expect(body.count > 70_000)
        let fitted = Layout.fit(body, width: 312, font: Self.font)
        #expect(fitted.lines == Layout.maxLines && fitted.cut && fitted.hiddenLines == 10_000 - Layout.maxLines)
        #expect(fitted.text.count < 200)
    }

    @Test func anEmptyBodyShowsNothing() {
        let fitted = Layout.fit("", width: 312, font: Self.font)
        #expect(fitted.text.isEmpty && fitted.lines == 0 && !fitted.cut && fitted.size == .zero)
    }

    @Test func theTextsLinesAreFurtherApartThanTheFontsOwn() {
        let attributes = Layout.attributes(Self.font)
        let paragraph = attributes[.paragraphStyle] as? NSParagraphStyle
        #expect(paragraph?.lineSpacing == Layout.lineSpacing && paragraph?.alignment == .left)
        #expect(Layout.attributes(Self.font, color: .labelColor)[.foregroundColor] as? NSColor == .labelColor)
        #expect(attributes[.foregroundColor] == nil)
    }

    // MARK: - Where it goes

    static let visible = CGRect(x: 0, y: 0, width: 1280, height: 690)

    @Test func onTheRightAsWideAsItWantsUpToTheMost() throws {
        let panel = CGRect(x: 200, y: 300, width: 300, height: 220)
        var asked: [CGFloat] = []
        let frame = try #require(Layout.frame(panel: panel, rowTop: 480, visible: Self.visible) { width in
            asked.append(width)
            return CGSize(width: 220, height: 150)
        })
        #expect(asked == [Layout.maxWidth], "the room on the right is more than the most: the most is offered")
        #expect(frame == CGRect(x: panel.maxX + ImagePreviewLayout.gap, y: 330, width: 220, height: 150))
    }

    @Test func aWindowWiderThanTheRoomOfferedIsKeptToIt() throws {
        let panel = CGRect(x: 200, y: 300, width: 300, height: 220)
        let frame = try #require(Layout.frame(panel: panel, rowTop: 480, visible: Self.visible) { _ in CGSize(width: 900, height: 100) })
        #expect(frame.width == Layout.maxWidth)
    }

    @Test func onTheLeftOnlyWithoutTheLeastRoomOnTheRight() throws {
        // 159 pt on the right: too little; the left has the most.
        let panel = CGRect(x: 800, y: 300, width: 1280 - 159 - ImagePreviewLayout.gap - 800, height: 220)
        var asked: [CGFloat] = []
        let frame = try #require(Layout.frame(panel: panel, rowTop: 480, visible: Self.visible) { width in
            asked.append(width)
            return CGSize(width: min(width, 300), height: 150)
        })
        #expect(asked == [Layout.maxWidth])
        #expect(frame.maxX == panel.minX - ImagePreviewLayout.gap && frame.width == 300 && !frame.intersects(panel))
        // 160 pt on the right: there, that narrow.
        let wider = CGRect(x: 800, y: 300, width: 1280 - 160 - ImagePreviewLayout.gap - 800, height: 220)
        let right = try #require(Layout.frame(panel: wider, rowTop: 480, visible: Self.visible) { CGSize(width: $0, height: 150) })
        #expect(right.minX == wider.maxX + ImagePreviewLayout.gap && right.width == Layout.minWidth)
    }

    @Test func narrowerOnTheLeftWhereItsRoomIsLess() throws {
        let panel = CGRect(x: 208, y: 300, width: 1280 - 208 - 100, height: 220)
        let frame = try #require(Layout.frame(panel: panel, rowTop: 480, visible: Self.visible) { CGSize(width: $0, height: 150) })
        #expect(frame.minX == Self.visible.minX && frame.width == 200 && frame.maxX == panel.minX - ImagePreviewLayout.gap)
    }

    @Test func theTopAtTheRowsUnlessThatLeavesTheScreen() throws {
        let panel = CGRect(x: 200, y: 20, width: 300, height: 120)
        let size: (CGFloat) -> CGSize = { _ in CGSize(width: 200, height: 300) }
        let low = try #require(Layout.frame(panel: panel, rowTop: 130, visible: Self.visible, size: size))
        #expect(low.minY == Self.visible.minY, "moved up onto the screen")
        let high = try #require(Layout.frame(panel: panel, rowTop: 400, visible: Self.visible, size: size))
        #expect(high.maxY == 400)
    }

    @Test func noneForAnEmptyWindow() {
        let panel = CGRect(x: 200, y: 300, width: 300, height: 220)
        #expect(Layout.frame(panel: panel, rowTop: 480, visible: Self.visible) { _ in .zero } == nil)
    }
}
