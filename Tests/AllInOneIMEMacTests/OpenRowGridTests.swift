import CoreGraphics
import Testing
@testable import AllInOneIMEMac

struct OpenRowGridTests {
    private func grid(_ pages: [[CGFloat]], keeping kept: [CGFloat] = []) -> OpenRowGrid {
        OpenRowGrid(pages: pages.map { $0.map { CGSize(width: $0, height: 30) } }, keeping: kept, spacing: 4, lineSpacing: 2, maxWidth: 600)
    }

    @Test func pagesOfOneLineShareTheWidestCellsColumns() {
        let made = grid([[100, 60, 100], [80, 90, 120]])
        #expect(made.columns == [100, 90, 120])
        #expect(made.pages.allSatisfy { $0.map(\.minX) == [0, 104, 198] && OpenRowGrid.lineCount($0) == 1 })
    }

    @Test func aPageThatWouldWidenTheColumnsTooMuchStillTakesOneLineOnThem() {
        let made = grid([[110, 110, 110, 110, 110], [100, 100, 100, 100, 100], [260, 100, 100]])
        #expect(made.columns == [110, 110, 110, 110, 110])
        #expect(made.pages.map(OpenRowGrid.lineCount) == [1, 1, 1])
        #expect(made.pages[2].map(\.minX) == [0, 342, 456], "\(made.pages[2])")
    }

    @Test func pagesThatWrapShareColumnsToo() {
        let made = grid([[170, 170, 170, 170, 170], [160, 170, 150, 170, 160]])
        #expect(made.pages.map(OpenRowGrid.lineCount) == [2, 2])
        #expect(made.pages[0].map(\.minX) == made.pages[1].map(\.minX), "\(made.pages)")
    }

    @Test func columnsAlreadyShownStayWhileTheyFit() {
        #expect(grid([[80, 80]], keeping: [100, 90]).columns == [100, 90])
        #expect(grid([[300, 290]], keeping: [320, 290]).columns == [300, 290])
    }

    @Test func noCellPassesTheWidestLineOrMeetsItsNeighbour() {
        for made in [grid([[590], [300, 300, 20], [120, 40, 400, 60, 90]]), grid([[200, 390], [390, 200], [10, 10, 10, 10, 10]])] {
            for page in made.pages {
                #expect(page.allSatisfy { $0.maxX <= 600 }, "\(page)")
                #expect(zip(page, page.dropFirst()).allSatisfy { $0.minY < $1.minY || $0.maxX + 4 <= $1.minX }, "\(page)")
            }
        }
    }
}
