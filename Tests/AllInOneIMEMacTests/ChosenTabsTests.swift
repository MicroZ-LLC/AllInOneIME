import AllInOneIMEMac
import ApplicationServices
import Testing

struct ChosenTabsTests {
    private static var browser: FixtureTree { FixtureTree("""
    AXWindow
      AXGroup
        AXWebArea
          AXGroup
            AXTabGroup
              AXRadioButton/AXTabButton id=elsewhereInPage titled=Newest
          AXGroup
            AXTabGroup
              AXRadioButton/AXTabButton id=draft titled=Draft
              AXRadioButton/AXTabButton id=preview titled=Preview
            AXGroup/AXTabPanel described=Draft
              AXTextArea titled=Comment <== FOCUSED
      AXGroup
        AXTabGroup
          AXRadioButton/AXTabButton id=mail
          AXRadioButton/AXTabButton id=notes
      AXWebArea
        AXTabGroup
          AXRadioButton/AXTabButton id=anotherPage
    """) }

    private static var editor: FixtureTree { FixtureTree("""
    AXWindow
      AXWebArea
        AXGroup described=notes.md
          AXTextArea <== FOCUSED
        AXGroup
          AXTabGroup
            AXRadioButton/AXTabButton id=left described=notes.md
          AXTabGroup
            AXRadioButton/AXTabButton id=right described=notes.md
          AXTabGroup
            AXRadioButton/AXTabButton id=output described=Output
    """) }

    private static func ids(_ tabs: [Int], in tree: FixtureTree) -> [String] { tabs.compactMap { tree.string($0, "AXDOMIdentifier") } }

    private static func finder(in tree: FixtureTree, _ chosen: Set<String>, elements: Int = 1000) -> ChosenTabs<FixtureTree> {
        ChosenTabs(in: tree, elements: elements) { tree.string($0, "AXDOMIdentifier").map(chosen.contains) == true }
    }

    private static func inPages(of tree: FixtureTree, _ chosen: Set<String>, elements: Int = 1000) throws -> [String] {
        var tabs = finder(in: tree, chosen, elements: elements)
        return ids(tabs.inPagesOutermostFirst(around: try #require(tree.focused)), in: tree)
    }

    private static func inWindow(_ tree: FixtureTree, _ chosen: Set<String>, elements: Int = 1000) -> [String] {
        var tabs = finder(in: tree, chosen, elements: elements)
        return ids(tabs.inWindow(0), in: tree)
    }

    private static let chosen: Set<String> = ["notes", "elsewhereInPage", "draft", "anotherPage"]

    @Test func theBrowsersTabIsFoundFromTheWindowWithoutLookingIntoPages() {
        #expect(Self.inWindow(Self.browser, Self.chosen) == ["notes"])
    }

    @Test func inThePageItIsTheTabThatWhatHoldsTheFieldIsNamedAfter() throws {
        #expect(try Self.inPages(of: Self.browser, Self.chosen) == ["draft"])
        #expect(try Self.inPages(of: Self.editor, ["left", "output"]) == ["left"])
    }

    @Test func aTabThatHasNothingToDoWithTheFieldIsLeftAlone() throws {
        #expect(try Self.inPages(of: Self.browser, ["elsewhereInPage"]).isEmpty)
        #expect(try Self.inPages(of: Self.browser, ["preview"]).isEmpty)
        #expect(try Self.inPages(of: Self.editor, ["output"]).isEmpty)
    }

    @Test func aFieldWithoutANameHasNoTab() throws {
        let tree = FixtureTree("""
        AXWindow
          AXWebArea
            AXTabGroup
              AXRadioButton/AXTabButton id=unnamed
            AXGroup titled=
              AXTextArea <== FOCUSED
        """)
        #expect(try Self.inPages(of: tree, ["unnamed"]).isEmpty)
    }

    @Test func whereSeveralAreChosenNobodyKnowsWhichHoldsTheField() throws {
        #expect(try Self.inPages(of: Self.editor, ["left", "right"]).isEmpty)
        #expect(Self.inWindow(Self.browser, ["mail", "notes"]).isEmpty)
    }

    @Test func aWindowWithoutTabsHasNone() throws {
        let tree = FixtureTree("""
        AXWindow
          AXScrollArea
            AXTextArea <== FOCUSED
          AXButton
        """)
        #expect(try Self.inPages(of: tree, ["any"]).isEmpty && Self.inWindow(tree, ["any"]).isEmpty)
    }

    @Test func aLongPageIsNotReadToItsEnd() throws {
        #expect(try Self.inPages(of: Self.browser, Self.chosen, elements: 1).isEmpty)
    }

    @Test(arguments: 1...6) func aTabFoundBeforeTheLookEndedEarlyMayNotBeTheOnlyOne(elements: Int) throws {
        #expect(try Self.inPages(of: Self.editor, ["left", "right"], elements: elements).isEmpty)
        #expect(try Self.inPages(of: Self.editor, ["left"], elements: elements).isEmpty)
        #expect(try Self.inPages(of: Self.editor, ["left"], elements: 7) == ["left"])
    }

    @Test func aTabDeepInTheWindowCountsAsWell() {
        let deep = (1...20).map { String(repeating: "  ", count: $0) + "AXGroup" }.joined(separator: "\n")
        let tree = FixtureTree("""
        AXWindow
          AXRadioButton/AXTabButton id=shallow
        \(deep)
        \(String(repeating: "  ", count: 21))AXRadioButton/AXTabButton id=deep
        """)
        #expect(Self.inWindow(tree, ["shallow", "deep"]).isEmpty)
        #expect(Self.inWindow(tree, ["deep"]) == ["deep"])
    }

    @Test func theSameInAWindow() {
        #expect((1...7).allSatisfy { Self.inWindow(Self.browser, ["mail"], elements: $0).isEmpty })
        #expect(Self.inWindow(Self.browser, ["mail"], elements: 8) == ["mail"])
    }
}
