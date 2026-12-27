import AllInOneIMEMac
import CoreGraphics
import Testing

struct BesideLayoutTests {
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
    static let size = CGSize(width: 320, height: 200)

    static func list(beside command: CGRect, above: Bool = false, size: CGSize = size) -> (frame: CGRect, edge: BesideLayout.Edge) {
        BesideLayout.list(size, beside: kept(command, above: above), commandIsAboveCaret: above, visible: screen)
    }

    static func kept(_ command: CGRect, above: Bool = false) -> BesideLayout.Kept {
        BesideLayout.Kept(command: command, caret: caret(of: command, above: above))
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

    @Test func aListTallerThanTheRoomBesideTheCommandGoesAcrossTheCaretsLineNotOverIt() {
        let low = CGRect(x: 100, y: 56, width: 600, height: 90), overIt = Self.list(beside: low)
        #expect(overIt.edge == .right && overIt.frame.minY == Self.caret(of: low, above: false).maxY + 4, "\(overIt)")
        let high = CGRect(x: 100, y: 780, width: 600, height: 90), underIt = Self.list(beside: high, above: true)
        #expect(underIt.edge == .right && underIt.frame.maxY == Self.caret(of: high, above: true).minY - 4, "\(underIt)")
    }

    @Test func aPreviewGoesOverTheListWhenUnderItWouldCoverTheCaretsLine() {
        let command = CGRect(x: 100, y: 204, width: 600, height: 90), list = Self.list(beside: command, above: true).frame
        let placed = BesideLayout.preview(of: list, beside: Self.kept(command, above: true), visible: Self.screen) { _ in CGSize(width: 200, height: 100) }
        #expect(placed?.minY == list.maxY + 8, "\(String(describing: placed))")
    }

    @Test func aPreviewWithoutRoomUnderTheListIsAtItsOuterSide() {
        let command = CGRect(x: 100, y: 180, width: 600, height: 200), list = Self.list(beside: command).frame
        let onRight = BesideLayout.preview(of: list, beside: Self.kept(command), visible: Self.screen) { _ in CGSize(width: 280, height: 270) }
        #expect(onRight == CGRect(x: 1036, y: 110, width: 280, height: 270), "\(String(describing: onRight))")
        let far = CGRect(x: 820, y: 180, width: 600, height: 200), listOnLeft = Self.list(beside: far).frame
        let onLeft = BesideLayout.preview(of: listOnLeft, beside: Self.kept(far), visible: Self.screen) { _ in CGSize(width: 280, height: 270) }
        #expect(onLeft == CGRect(x: 204, y: 110, width: 280, height: 270), "\(String(describing: onLeft))")
    }

    @Test func aPreviewWithRoomNowhereIsNotShown() {
        let command = CGRect(x: 100, y: 180, width: 600, height: 200), list = Self.list(beside: command).frame
        let placed = BesideLayout.preview(of: list, beside: Self.kept(command), visible: Self.screen) { _ in CGSize(width: 280, height: 600) }
        #expect(placed == nil, "\(String(describing: placed))")
    }

    @Test func aPreviewNeverCoversTheCaretsLine() {
        let command = CGRect(x: 100, y: 204, width: 600, height: 90), list = CGRect(x: 708, y: 204, width: 320, height: 640)
        let placed = BesideLayout.preview(of: list, beside: Self.kept(command, above: true), visible: Self.screen) { _ in CGSize(width: 200, height: 100) }
        #expect(placed == CGRect(x: 1036, y: 744, width: 200, height: 100), "\(String(describing: placed))")
    }

    @Test func withNoRoomBesideOrUnderItIsOverTheCaretNotOnIt() {
        let command = CGRect(x: 250, y: 100, width: 950, height: 200), placed = Self.list(beside: command)
        #expect(placed.edge == .above && placed.frame.minY == Self.caret(of: command, above: false).maxY + 8, "\(placed)")
    }

    @Test func whereNothingFitsTheListIsAsTallAsTheRoomAndCoversNeither() throws {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 700), size = CGSize(width: 500, height: 400)
        let kept = BesideLayout.Kept(command: CGRect(x: 200, y: 160, width: 600, height: 200), caret: CGRect(x: 220, y: 364, width: 1, height: 20))
        let room = try #require(BesideLayout.roomWhereNothingFits(size, beside: kept, commandIsAboveCaret: false, visible: screen))
        #expect(room == 308)
        let shorter = CGSize(width: 500, height: room)
        let placed = BesideLayout.list(shorter, beside: kept, commandIsAboveCaret: false, visible: screen)
        #expect(placed.frame == CGRect(x: 200, y: 392, width: 500, height: 308) && screen.contains(placed.frame), "\(placed)")
        #expect(BesideLayout.roomWhereNothingFits(shorter, beside: kept, commandIsAboveCaret: false, visible: screen) == nil)
    }

    @Test func aListTooTallForEitherSideOfTheCaretsLineIsShorterBesideTheCommandToo() throws {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 700), size = CGSize(width: 320, height: 400)
        let kept = BesideLayout.Kept(command: CGRect(x: 100, y: 246, width: 600, height: 90), caret: CGRect(x: 120, y: 340, width: 1, height: 20))
        let room = try #require(BesideLayout.roomWhereNothingFits(size, beside: kept, commandIsAboveCaret: false, visible: screen))
        let placed = BesideLayout.list(CGSize(width: 320, height: room), beside: kept, commandIsAboveCaret: false, visible: screen)
        #expect(room == 336 && placed.edge == .right && placed.frame == CGRect(x: 708, y: 0, width: 320, height: 336), "\(room) \(placed)")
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
        let text = try #require(BesideLayout.preview(of: list, beside: Self.kept(command), visible: Self.screen) { CGSize(width: $0 + 50, height: 120) })
        #expect(text == CGRect(x: list.minX, y: list.minY - 128, width: list.width, height: 120), "\(text)")
        let image = try #require(BesideLayout.image(CGSize(width: 616, height: 300), inset: 6, list: list, beside: Self.kept(command), visible: Self.screen))
        #expect(image.image == CGSize(width: 308, height: 150) && image.frame.width == 320 && image.frame.maxY == list.minY - 8, "\(image)")
        let low = CGRect(x: 100, y: 0, width: 600, height: 60), lowList = CGRect(x: 100, y: 68, width: 320, height: 60)
        let over = BesideLayout.preview(of: lowList, beside: Self.kept(low), visible: Self.screen) { _ in CGSize(width: 200, height: 100) }
        #expect(over?.minY == 136, "no room under it: over it (\(String(describing: over)))")
        #expect(BesideLayout.direction(of: text, from: list) == "under the panel")
    }
}
