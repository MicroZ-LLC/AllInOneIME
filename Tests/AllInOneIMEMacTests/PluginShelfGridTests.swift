import AllInOneIMEMac
import Testing

struct PluginShelfGridTests {
    private let grid = PluginShelfGrid(sections: [["a", "b", "c"], ["d", "e", "f", "g", "h"]], columns: 4)

    @Test func leftAndRightGoThroughBothPartsAndStopAtTheEnds() {
        #expect(grid.moved(from: "a", .left) == "a")
        #expect(grid.moved(from: "c", .right) == "d")
        #expect(grid.moved(from: "d", .left) == "c")
        #expect(grid.moved(from: "h", .right) == "h")
    }

    @Test func upAndDownKeepTheColumnOrTakeTheLastOfAShorterRow() {
        #expect(grid.moved(from: "b", .down) == "e")
        #expect(grid.moved(from: "g", .down) == "h")
        #expect(grid.moved(from: "g", .up) == "c")
        #expect(grid.moved(from: "a", .up) == "a")
        #expect(grid.moved(from: "h", .down) == "h")
    }

    @Test func withNothingChosenAnArrowTakesTheFirst() {
        #expect(grid.moved(from: nil, .down) == "a")
        #expect(grid.moved(from: "gone", .left) == "a")
        #expect(PluginShelfGrid(sections: [[], []], columns: 4).moved(from: nil, .right) == nil)
    }

    @Test func theColumnsFollowTheWidth() {
        #expect(PluginShelfGrid.columns(width: 609) == 6)
        #expect(PluginShelfGrid.columns(width: 490) == 4)
        #expect(PluginShelfGrid.columns(width: 10) == 1)
    }

    @Test func aRowsLineLeavesOutTheNameItAlreadyShows() {
        #expect(SummaryDetail.of("润色：同一种语言的几种说法", title: "润色") == "同一种语言的几种说法")
        #expect(SummaryDetail.of("Reply: paste their message", title: "Reply") == "paste their message")
        #expect(SummaryDetail.of("日期计算（日历）", title: "日期计算") == "日历")
        #expect(SummaryDetail.of("Open the settings", title: "Open") == "Open the settings")
        #expect(SummaryDetail.of("Stock quotes", title: "stock") == "Stock quotes")
        #expect(SummaryDetail.of("Reply:", title: "Reply") == "Reply:")
    }
}
