import AllInOneIMEMac
import ApplicationServices
import Testing

struct ChosenTabsTests {
    private static var browser: FixtureTree { FixtureTree("""
    AXWindow
      AXGroup
        AXTabGroup
          AXRadioButton/AXTabButton id=mail
          AXRadioButton/AXTabButton id=notes
      AXGroup
        AXWebArea
          AXGroup
            AXTabGroup
              AXRadioButton/AXTabButton id=elsewhereInPage
          AXGroup
            AXTabGroup
              AXRadioButton/AXTabButton id=draft
              AXRadioButton/AXTabButton id=preview
            AXTextArea <== FOCUSED
      AXWebArea
        AXTabGroup
          AXRadioButton/AXTabButton id=anotherPage
    """) }

    private static func tabs(in tree: FixtureTree, chosen: Set<String>, elements: Int = 1200) throws -> [String] {
        var tabs = ChosenTabs(in: tree, elements: elements) { tree.string($0, "AXDOMIdentifier").map(chosen.contains) == true }
        return tabs.outermostFirst(around: try #require(tree.focused)).compactMap { tree.string($0, "AXDOMIdentifier") }
    }

    @Test func theNearestTabOfThePageAndTheBrowsersTabAreRemembered() throws {
        let tabs = try Self.tabs(in: Self.browser, chosen: ["notes", "elsewhereInPage", "draft", "anotherPage"])
        #expect(tabs == ["notes", "draft"])
    }

    @Test func aWindowWithoutTabsHasNone() throws {
        let tree = FixtureTree("""
        AXWindow
          AXScrollArea
            AXTextArea <== FOCUSED
          AXButton
        """)
        #expect(try Self.tabs(in: tree, chosen: ["any"]).isEmpty)
    }

    @Test func itStopsAfterSoManyElements() throws {
        #expect(try Self.tabs(in: Self.browser, chosen: ["notes", "draft"], elements: 2) == ["draft"])
    }
}
