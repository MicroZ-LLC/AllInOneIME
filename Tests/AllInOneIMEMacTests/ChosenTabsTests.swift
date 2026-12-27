import AllInOneIMEMac
import ApplicationServices
import Testing

struct ChosenTabsTests {
    private static var browser: FixtureTree { FixtureTree("""
    AXWindow titled=Notes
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
          AXRadioButton/AXTabButton id=mail titled=Mail
          AXRadioButton/AXTabButton id=notes titled=Notes
      AXWebArea
        AXTabGroup
          AXRadioButton/AXTabButton id=anotherPage titled=Notes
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
        var tree = Self.browser
        for tab in tree.nodes.indices where Self.ids([tab], in: tree) == ["mail"] { tree.set(kAXTitleAttribute, of: tab, to: "Notes") }
        #expect(Self.inWindow(tree, ["mail", "notes"]).isEmpty)
    }

    @Test(arguments: [("Notes", "Notes", true), ("Notes - Browser", "Notes", true), ("Notes – Browser", "Notes - Playing - 120 MB", true),
                      ("Work — Notes", "Notes", true), ("Q3 - Notes - Browser", "Q3 - Notes", true), ("Notes", "Format", false),
                      ("Notes of today", "Notes", false), ("", "Notes", false), ("Notes", "", false)])
    func theWindowsTabIsTheOneItIsNamedAfter(window: String, tab: String, isTheOne: Bool) {
        var tree = FixtureTree("""
        AXWindow
          AXTabGroup
            AXRadioButton/AXTabButton id=tab
          AXTextArea <== FOCUSED
        """)
        tree.set(kAXTitleAttribute, of: 0, to: window)
        tree.set(kAXTitleAttribute, of: 2, to: tab)
        #expect(Self.inWindow(tree, ["tab"]) == (isTheOne ? ["tab"] : []))
    }

    @Test func theTabsOfAnInspectorAreLeftAlone() {
        let tree = FixtureTree("""
        AXWindow titled=Notes
          AXTabGroup
            AXRadioButton/AXTabButton id=notes titled=Notes
          AXTextArea <== FOCUSED
          AXGroup
            AXTabGroup
              AXRadioButton/AXTabButton id=format titled=Format
              AXRadioButton/AXTabButton id=document titled=Document
        """)
        #expect(Self.inWindow(tree, ["notes", "format"]) == ["notes"] && Self.inWindow(tree, ["format"]).isEmpty)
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
        AXWindow titled=Notes
          AXRadioButton/AXTabButton id=shallow titled=Notes
        \(deep)
        \(String(repeating: "  ", count: 21))AXRadioButton/AXTabButton id=deep titled=Notes
        """)
        #expect(Self.inWindow(tree, ["shallow", "deep"]).isEmpty)
        #expect(Self.inWindow(tree, ["deep"]) == ["deep"])
    }

    @Test func theSameInAWindow() {
        #expect((1...7).allSatisfy { Self.inWindow(Self.browser, ["notes"], elements: $0).isEmpty })
        #expect(Self.inWindow(Self.browser, ["notes"], elements: 8) == ["notes"])
    }
}
