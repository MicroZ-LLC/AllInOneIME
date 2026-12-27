import AllInOneIMEMac
import CoreGraphics
import Testing

struct BesideLayoutTests {
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
    static let size = CGSize(width: 320, height: 200)

    static func list(beside command: CGRect, above: Bool = false, size: CGSize = size) -> (frame: CGRect, edge: BesideLayout.Edge) {
        BesideLayout.list(size, beside: command, caret: caret(of: command, above: above), commandIsAboveCaret: above, visible: screen)
    }

    static func caret(of command: CGRect, above: Bool) -> CGRect {
        CGRect(x: command.minX + 20, y: above ? command.minY - 24 : command.maxY + 4, width: 1, height: 20)
    }

    @Test func itStandsOnTheRightTheTopsLevel() {
        let command = CGRect(x: 100, y: 400, width: 600, height: 240), placed = Self.list(beside: command)
        #expect(placed.edge == .right && placed.frame == CGRect(x: 708, y: 440, width: 320, height: 200), "\(placed)")
    }

    @Test func besideACommandAboveTheCaretItsBottomIsLevelSoTheCaretsLineStaysClear() {
        let command = CGRect(x: 100, y: 504, width: 600, height: 90), placed = Self.list(beside: command, above: true)
        #expect(placed.edge == .right && placed.frame == CGRect(x: 708, y: 504, width: 320, height: 200), "\(placed)")
    }

    @Test func withNoRoomBesideOrUnderItIsOverTheCaretNotOnIt() {
        let command = CGRect(x: 250, y: 100, width: 950, height: 200), placed = Self.list(beside: command)
        #expect(placed.edge == .above && placed.frame.minY == Self.caret(of: command, above: false).maxY + 8, "\(placed)")
    }

    @Test func withoutRoomOnTheRightItStandsOnTheLeft() {
        let command = CGRect(x: 800, y: 400, width: 600, height: 240), placed = Self.list(beside: command)
        #expect(placed.edge == .left && placed.frame.maxX == command.minX - 8, "\(placed)")
    }

    @Test func withoutRoomOnEitherSideItGoesUnderTheCommandAwayFromTheCaret() {
        let command = CGRect(x: 250, y: 400, width: 950, height: 200)
        let under = Self.list(beside: command), over = Self.list(beside: command, above: true)
        #expect(under.edge == .below && under.frame.maxY == command.minY - 8 && under.frame.minX == command.minX, "\(under)")
        #expect(over.edge == .above && over.frame.minY == command.maxY + 8, "\(over)")
    }

    @Test func nearTheScreensBottomItStaysOnTheScreen() {
        let command = CGRect(x: 100, y: 10, width: 600, height: 100), placed = Self.list(beside: command)
        #expect(placed.edge == .right && Self.screen.contains(placed.frame), "\(placed)")
    }

    @Test func aRowsPreviewIsUnderTheListNoWiderAndNeverOverTheCommand() throws {
        let command = CGRect(x: 100, y: 400, width: 600, height: 240), list = Self.list(beside: command).frame
        let text = try #require(BesideLayout.preview(of: list, command: command, visible: Self.screen) { CGSize(width: $0 + 50, height: 120) })
        #expect(text == CGRect(x: list.minX, y: list.minY - 128, width: list.width, height: 120), "\(text)")
        let image = try #require(BesideLayout.image(CGSize(width: 616, height: 300), inset: 6, list: list, command: command, visible: Self.screen))
        #expect(image.image == CGSize(width: 308, height: 150) && image.frame.width == 320 && image.frame.maxY == list.minY - 8, "\(image)")
        let low = CGRect(x: 100, y: 0, width: 600, height: 60), lowList = CGRect(x: 100, y: 68, width: 320, height: 60)
        let over = BesideLayout.preview(of: lowList, command: low, visible: Self.screen) { _ in CGSize(width: 200, height: 100) }
        #expect(over?.minY == 136, "no room under it: over it (\(String(describing: over)))")
        #expect(BesideLayout.direction(of: text, from: list) == "under the panel")
    }
}
