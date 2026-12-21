import Testing

struct LarkWebAreaTimeAcceptanceTests {
    static let slack = 5

    enum Page: String, CaseIterable, CustomTestStringConvertible {
        case plain, withSidebarBesideTheList, withNavigationBesideTheColumn
        var testDescription: String { rawValue }

        var parts: LarkParts {
            var parts = LarkParts.bare()
            switch self {
            case .plain: break
            case .withSidebarBesideTheList:
                parts.besideList = LarkCompetingListsAcceptanceTests.sidebar(LarkReal.sidebarOverlap)
            case .withNavigationBesideTheColumn:
                parts.besideColumn = [LarkConversation.group(at: 0, subrole: "AXLandmarkNavigation", frame: LarkReal.sidebarOverlap),
                                      LarkConversation.text(LarkConversation.otherChats[0], at: 1, frame: LarkReal.sidebarOverlap)]
            }
            return parts
        }
    }

    @Test(arguments: Page.allCases)
    func whereverTheTimeRunsOutAReadGivesTheWholeConversationOrNothingForTheOneReasonThePageCouldNotBeCheckedWhole(page: Page) {
        let tree = LarkTree(LarkConversation.window(page.parts))
        let control = LarkPane.outcome(LarkWatchedTree(base: tree), focused: tree.focused)
        #expect(control.lines == LarkConversation.transcript && control.refusal == nil, "control: within its time: \(control.lines), \(control.refusal ?? "no refusal")")
        let watched = LarkWatchedTree(base: tree)
        _ = LarkPane.outcome(watched, focused: tree.focused)
        let needed = watched.calls.count
        #expect(needed > 20, "premise: a complete read made only \(needed) reads")
        var gaveNothing = 0
        for point in 1...(needed + Self.slack) {
            let outcome = LarkPane.outcome(LarkWatchedTree(base: tree, timeUpAfter: point), focused: tree.focused)
            if outcome.lines == LarkConversation.transcript && outcome.refusal == nil { continue }
            gaveNothing += 1
            #expect(outcome.lines.isEmpty && outcome.source == nil, "time up after \(point) of \(needed) reads: text was taken: \(outcome.lines)")
            #expect(outcome.refusal == LarkReason.notWhole, "time up after \(point) of \(needed) reads: the reason was \(outcome.refusal ?? "none")")
        }
        #expect(gaveNothing > 0, "premise: no time-up point cut the read short")
    }

    @Test func aComposersFocusReadNotAnsweredWithTimeLeftTakesNothingForTheReasonARead() {
        let tree = LarkTree.bare()
        let control = LarkPane.outcome(LarkWatchedTree(base: tree), focused: tree.focused)
        #expect(control.lines == LarkConversation.transcript, "control: the tree answering gave \(control.lines)")
        let outcome = LarkPane.outcome(LarkWatchedTree(base: tree, unansweredFocus: [tree.focused]), focused: tree.focused)
        LarkPane.expectNothing(outcome, "the focus read of the composer was not answered", because: LarkReason.unanswered)
        #expect(outcome.cutShort == true, "the walk was not marked cut short")
    }

    @Test func aFocusThatLeavesTheComposerWhileTheValuesAreReadMeansNothingIsTaken() {
        let tree = LarkTree.bare()
        let control = LarkPane.outcome(LarkWatchedTree(base: tree), focused: tree.focused)
        #expect(control.lines == LarkConversation.transcript, "control: the focus stays: \(control.lines)")
        let watched = LarkWatchedTree(base: tree, focusLostAfterValueReads: true)
        let outcome = LarkPane.outcome(watched, focused: tree.focused)
        #expect(!watched.calls.valueReads.isEmpty, "premise: no value was read")
        LarkPane.expectNothing(outcome, "the composer lost the focus after the first value was read", because: LarkReason.noFocus)
    }
}
