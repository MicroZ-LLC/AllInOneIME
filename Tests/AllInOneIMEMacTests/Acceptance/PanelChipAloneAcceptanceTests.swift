import AllInOneIMETestSupport
import Testing

@Suite(.serialized, .removesItsScratch)
struct PanelChipAloneAcceptanceTests {
    private func holds(_ scenario: String, _ argument: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        try PanelChipAloneChild.child.holds(scenario, argument, sourceLocation: sourceLocation)
    }

    @Test(arguments: ["below", "above", "edge"])
    func g1_onceTheNoticeIsGoneThePanelIsAsBigAsForTheChipAlone(place: String) throws { try holds("gone", place) }

    @Test(arguments: ["below", "above", "edge"])
    func g2_withANoticeThePanelGrowsAgain(place: String) throws { try holds("grows", place) }

    @Test(arguments: ["rows", "row", "footer", "draft", "candidates", "languages", "header", "waiting", "shorter-notice", "only-a-notice"])
    func g3_withAnythingElseInItThePanelGetsNoNarrower(part: String) throws { try holds("stays", part) }

    @Test(arguments: ["hints", "note", "detail", "settings", "handoff", "rows-to-come"])
    func g3_withAPartSeenLessOftenThePanelGetsNoNarrower(part: String) throws { try holds("stays", part) }

    @Test(arguments: ["light", "dark"])
    func g4_nothingIsDrawnOutsideTheChipAndTheChipIsWhole(look: String) throws { try holds("drawn", look) }

    @Test func g4_aClickOnTheSourceAndOnTheTargetFindsThem() throws { try holds("clicks", "below") }
}
