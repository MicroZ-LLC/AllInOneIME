import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

/// Collapsible long lists in Settings (0.7.7): the pure logic of `CollapsedRows`. Every such list (MCP servers, Your
/// Commands, Script Extensions, Plugins) collapses after three rows (owner, 2026-11-30: three, not five): a list of up
/// to 3 rows shows all of them and no toggle; 4 or more is collapsible. Collapsed it shows the first 3 rows (or exactly
/// the `pinned` ones), plus the `always` rows; expanded it shows all.
/// `UIText.choice` is global, so the suite is serialized and each test restores it.
@Suite(.serialized)
struct CollapsedRowsAcceptanceTests {
    private func withInterface<T>(_ choice: String, _ body: () throws -> T) rethrows -> T {
        let saved = UIText.choice
        UIText.choice = choice
        defer { UIText.choice = saved }
        return try body()
    }

    @Test func threeRowsShowAllWithoutToggle() {
        let rows = CollapsedRows(total: 3)
        #expect(!rows.isCollapsible)
        #expect(!rows.showsToggle)
        #expect(rows.shownIndexes == [0, 1, 2])
        #expect(rows.hiddenCount == 0)
    }

    @Test func fourRowsAreCollapsible() {
        let rows = CollapsedRows(total: 4)
        #expect(rows.isCollapsible)
        #expect(rows.showsToggle)
        #expect(rows.shownIndexes == [0, 1, 2])
        #expect(rows.hiddenCount == 1)
        #expect(CollapsedRows.threshold == 3)
    }

    @Test func fewerRowsShowAllAndPinnedIsIgnored() {
        #expect(CollapsedRows(total: 1).shownIndexes == [0])
        let rows = CollapsedRows(total: 3, pinned: [2])
        #expect(!rows.showsToggle)
        #expect(rows.shownIndexes == [0, 1, 2])
        #expect(rows.hiddenCount == 0)
    }

    @Test func collapsedShowsTheFirstThreeWhenNotPinned() {
        let rows = CollapsedRows(total: 12)
        #expect(rows.shownIndexes == [0, 1, 2])
        #expect(rows.hiddenCount == 9)
    }

    @Test func pinnedRowsAreShownExactly() {
        let rows = CollapsedRows(total: 9, pinned: [1, 4, 7])
        #expect(rows.shownIndexes == [1, 4, 7])
        #expect(rows.hiddenCount == 6)
    }

    @Test func emptyPinnedShowsNoRows() {
        let rows = CollapsedRows(total: 8, pinned: [])
        #expect(rows.shownIndexes.isEmpty)
        #expect(rows.hiddenCount == 8)
        #expect(rows.showsToggle)
    }

    @Test func pinnedIsReturnedAscending() {
        #expect(CollapsedRows(total: 9, pinned: [7, 1, 4]).shownIndexes == [1, 4, 7])
    }

    @Test func alwaysRowsAreAddedToTheFirstThree() {
        let rows = CollapsedRows(total: 10, always: [8])
        #expect(rows.shownIndexes == [0, 1, 2, 8])
        #expect(rows.hiddenCount == 6)
    }

    @Test func alwaysRowsAreAddedToPinned() {
        let rows = CollapsedRows(total: 10, pinned: [2], always: [9, 0])
        #expect(rows.shownIndexes == [0, 2, 9])
        #expect(rows.hiddenCount == 7)
    }

    @Test func alwaysRowAlreadyShownIsNotDuplicated() {
        let rows = CollapsedRows(total: 10, always: [1, 1])
        #expect(rows.shownIndexes == [0, 1, 2])
    }

    @Test func outOfRangeAndDuplicatePinnedAreIgnored() {
        let rows = CollapsedRows(total: 7, pinned: [3, -1, 3, 7, 99, 5, 5])
        #expect(rows.shownIndexes == [3, 5])
        #expect(rows.hiddenCount == 5)
    }

    @Test func outOfRangeAlwaysIsIgnored() {
        let rows = CollapsedRows(total: 7, always: [-2, 7, 100])
        #expect(rows.shownIndexes == [0, 1, 2])
    }

    @Test func expandedShowsAllRows() {
        let rows = CollapsedRows(total: 8, pinned: [2], expanded: true)
        #expect(rows.shownIndexes == Array(0..<8))
        #expect(rows.hiddenCount == 0)
        #expect(rows.showsToggle)
    }

    @Test func toggledFlipsAndRoundTrips() {
        let start = CollapsedRows(total: 8, pinned: [3], always: [6])
        let open = start.toggled()
        #expect(open != start)
        #expect(open.shownIndexes == Array(0..<8))
        #expect(open.toggled() == start)
        #expect(open.toggled().shownIndexes == [3, 6])
    }

    @Test func expandedIfHidesExpandsForAHiddenRow() {
        let rows = CollapsedRows(total: 10)
        let opened = rows.expandedIfHides(3)
        #expect(opened.shownIndexes == Array(0..<10))
        #expect(opened == rows.toggled())
    }

    @Test func expandedIfHidesKeepsTheListWhenTheRowIsShown() {
        let rows = CollapsedRows(total: 10, always: [8])
        #expect(rows.expandedIfHides(2) == rows)
        #expect(rows.expandedIfHides(8) == rows)
        let open = rows.toggled()
        #expect(open.expandedIfHides(9) == open)
    }

    @Test func expandedIfHidesOnAShortListChangesNothing() {
        let rows = CollapsedRows(total: 3)
        #expect(rows.expandedIfHides(2).shownIndexes == [0, 1, 2])
    }

    @Test func zeroAndNegativeTotalsShowNothing() {
        for total in [0, -3] {
            let rows = CollapsedRows(total: total)
            #expect(rows.shownIndexes.isEmpty)
            #expect(rows.hiddenCount == 0)
            #expect(!rows.isCollapsible)
            #expect(!rows.showsToggle)
        }
        #expect(CollapsedRows(total: 0, pinned: [0], always: [0], expanded: true).shownIndexes.isEmpty)
    }

    @Test func toggleTitlesInEnglish() {
        withInterface("en") {
            let rows = CollapsedRows(total: 12)
            #expect(rows.toggleTitle(.servers) == "Show all 12 servers ▸")
            #expect(rows.toggleTitle(.commands) == "Show all 12 commands ▸")
            #expect(rows.toggleTitle(.extensions) == "Show all 12 extensions ▸")
            #expect(rows.toggleTitle(.plugins) == "Show all 12 plugins ▸")
        }
    }

    @Test func toggleTitlesInChinese() {
        withInterface("zh") {
            let rows = CollapsedRows(total: 7)
            #expect(rows.toggleTitle(.servers) == "显示全部 7 个服务器 ▸")
            #expect(rows.toggleTitle(.commands) == "显示全部 7 个命令 ▸")
            #expect(rows.toggleTitle(.extensions) == "显示全部 7 个扩展 ▸")
            #expect(rows.toggleTitle(.plugins) == "显示全部 7 个插件 ▸")
        }
    }

    @Test func expandedTitleIsShowLessForEveryKind() {
        let rows = CollapsedRows(total: 9, expanded: true)
        let kinds: [CollapsedRows.Kind] = [.servers, .commands, .extensions, .plugins]
        withInterface("en") {
            for kind in kinds { #expect(rows.toggleTitle(kind) == "Show less ▴") }
        }
        withInterface("zh") {
            for kind in kinds { #expect(rows.toggleTitle(kind) == "收起 ▴") }
        }
    }

    @Test func titleCountsAllRowsNotTheHiddenOnes() {
        withInterface("en") {
            let rows = CollapsedRows(total: 20, pinned: [1, 2])
            #expect(rows.toggleTitle(.servers) == "Show all 20 servers ▸")
        }
    }

    @Test func accessibilityLabelsHaveNoArrows() {
        let kinds: [CollapsedRows.Kind] = [.servers, .commands, .extensions, .plugins]
        withInterface("en") {
            let closed = CollapsedRows(total: 4)
            #expect(closed.toggleAccessibilityLabel(.servers) == "Show all 4 servers")
            #expect(closed.toggleAccessibilityLabel(.plugins) == "Show all 4 plugins")
            #expect(closed.toggled().toggleAccessibilityLabel(.commands) == "Show less")
            for kind in kinds {
                for rows in [closed, closed.toggled()] {
                    let label = rows.toggleAccessibilityLabel(kind)
                    #expect(!label.contains("▸") && !label.contains("▴"))
                }
            }
        }
        withInterface("zh") {
            let closed = CollapsedRows(total: 4)
            #expect(closed.toggleAccessibilityLabel(.extensions) == "显示全部 4 个扩展")
            #expect(closed.toggled().toggleAccessibilityLabel(.servers) == "收起")
        }
    }

    /// Settings → Commands' Plugins, one of the lists: four plugins collapsed show the first three and the toggle
    /// "Show all 4 plugins".
    @Test func fourPluginsCollapseToThreeWithAToggle() {
        let plugins = ["one", "two", "three", "four"]
        let rows = CollapsedRows(total: plugins.count)
        #expect(rows.showsToggle)
        #expect(rows.shownIndexes == [0, 1, 2])
        #expect(rows.shown(plugins) == ["one", "two", "three"])
        #expect(rows.hiddenCount == 1)
        withInterface("en") {
            #expect(rows.toggleTitle(.plugins) == "Show all 4 plugins ▸")
            #expect(rows.toggleAccessibilityLabel(.plugins) == "Show all 4 plugins")
        }
        withInterface("zh") {
            #expect(rows.toggleTitle(.plugins) == "显示全部 4 个插件 ▸")
            #expect(rows.toggleAccessibilityLabel(.plugins) == "显示全部 4 个插件")
        }
        #expect(rows.toggled().shown(plugins) == plugins)
    }

    /// Three plugins show all three, with no toggle.
    @Test func threePluginsShowAllWithNoToggle() {
        let plugins = ["one", "two", "three"]
        let rows = CollapsedRows(total: plugins.count)
        #expect(!rows.isCollapsible)
        #expect(!rows.showsToggle)
        #expect(rows.shownIndexes == [0, 1, 2])
        #expect(rows.shown(plugins) == plugins)
        #expect(rows.hiddenCount == 0)
    }
}
