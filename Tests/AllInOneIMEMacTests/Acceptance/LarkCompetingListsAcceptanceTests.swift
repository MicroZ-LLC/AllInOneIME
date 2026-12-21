import ApplicationServices
import CoreGraphics
import Testing

struct LarkCompetingListsAcceptanceTests {
    static let preview = "Preview: Gus sent the file"
    static let card = "Profile: Gus Example, product designer"
    static let result = "Search result: Hana Example"
    static let embedded = "Embedded preview: not-this-chat"
    static let leftOutSubroles = ["AXApplicationAlert", "AXApplicationAlertDialog", "AXApplicationDialog", "AXApplicationStatus",
                                  "AXUserInterfaceTooltip", "AXLandmarkBanner", "AXLandmarkSearch", "AXApplicationTimer",
                                  "AXApplicationMarquee", "AXApplicationLog", "AXLandmarkNavigation", "AXLandmarkComplementary",
                                  "AXTabPanel", "AXSecureTextField", "AXSearchField"]
    static let overlayTextSubroles = ["AXApplicationStatus", "AXApplicationAlert", "AXUserInterfaceTooltip", "AXLandmarkBanner",
                                      "AXLandmarkSearch", "AXApplicationTimer", "AXApplicationMarquee"]

    enum Level: String, CaseIterable, CustomTestStringConvertible {
        case besideTheList, oneLevelHigher
        var testDescription: String { rawValue }

        func parts(_ extra: [LarkNode]) -> LarkParts {
            var parts = LarkParts.bare()
            if self == .besideTheList { parts.besideList = extra } else { parts.besideColumn = extra }
            return parts
        }
    }

    static func sidebar(_ frame: CGRect) -> [LarkNode] {
        [LarkConversation.group(at: 0, frame: frame), LarkConversation.text(preview, at: 1, frame: frame)]
    }

    @Test(arguments: Level.allCases)
    func aSidebarThatOverlapsTheComposersColumnByOnePointIsNeverTakenAndTheMessagesAre(level: Level) {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts.bare()), "control: no sidebar")
        let outcome = LarkPane.outcome(level.parts(Self.sidebar(LarkReal.sidebarOverlap)))
        #expect(!outcome.lines.contains { $0.contains(Self.preview) }, "the sidebar overlapping the box by one point was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a sidebar overlapping the composer's column (\(level.rawValue))")
    }

    static func profileCard(_ frame: CGRect = LarkReal.competitor) -> [LarkNode] {
        [LarkConversation.group(at: 0, frame: frame), LarkConversation.text(card, at: 1, frame: frame)]
    }

    static func searchResults(_ frame: CGRect = LarkReal.competitor) -> [LarkNode] {
        [LarkNode(depth: 0, role: kAXListRole as String, frame: frame),
         LarkConversation.group(at: 1, frame: frame), LarkConversation.text(result, at: 2, frame: frame)]
    }

    static func secondMain(_ frame: CGRect = LarkReal.competitor) -> [LarkNode] {
        [LarkConversation.group(at: 0, subrole: "AXLandmarkMain", frame: frame), LarkConversation.text(preview, at: 1, frame: frame)]
    }

    static let competitors: [(String, [LarkNode], String)] = [
        ("a profile card", profileCard(), card), ("a list of search results", searchResults(), result),
        ("a second main landmark of other chats' previews", secondMain(), preview),
    ]

    @Test(arguments: competitors.map(\.0))
    func aSecondContainerAboveTheBoxInItsColumnMeansTwoListsAndNothingIsTaken(name: String) throws {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts.bare()), "control: the list alone")
        let (_, extra, text) = try #require(Self.competitors.first { $0.0 == name })
        var parts = LarkParts.bare()
        parts.besideList = extra
        let outcome = LarkPane.outcome(parts)
        LarkPane.expectNothing(outcome, name, because: LarkReason.moreThanOneList)
        #expect(!outcome.lines.contains { $0.contains(text) }, "\(name): its text was taken")
    }

    @Test(arguments: competitors.map(\.0))
    func theSameContainerOneLevelHigherIsNeverLookedAtAndTheMessagesAreTaken(name: String) throws {
        let (_, extra, text) = try #require(Self.competitors.first { $0.0 == name })
        var parts = LarkParts.bare()
        parts.besideColumn = extra
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains { $0.contains(text) }, "\(name) above the list's level was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, name)
    }

    static func embeddedPage(_ role: String) -> [LarkNode] {
        let frame = LarkReal.row(5)
        return [LarkNode(depth: 0, role: role, frame: frame), LarkConversation.group(at: 1, frame: frame),
                LarkConversation.text(embedded, at: 2, frame: frame)]
    }

    @Test func aWebAreaInsideTheMessageListMeansNothingIsTaken() {
        var control = LarkParts.bare()
        control.inList = Self.embeddedPage("AXGroup")
        let plain = LarkPane.outcome(control)
        #expect(plain.lines == LarkConversation.transcript + [Self.embedded], "control: the same subtree as a plain group gave \(plain.lines)")
        var parts = LarkParts.bare()
        parts.inList = Self.embeddedPage("AXWebArea")
        let outcome = LarkPane.outcome(parts)
        LarkPane.expectNothing(outcome, "a web area inside the message list", because: LarkReason.pageInList)
        #expect(!outcome.lines.contains { $0.contains(Self.embedded) }, "the embedded page's text was taken")
    }

    @Test(arguments: overlayTextSubroles)
    func aTextThatCarriesAnOverlaySubroleItselfIsNeverTakenAndTheMessagesAre(subrole: String) {
        var control = LarkParts.bare()
        control.inList = [LarkConversation.text(Self.embedded, at: 0, frame: LarkReal.row(5))]
        #expect(LarkPane.outcome(control).lines == LarkConversation.transcript + [Self.embedded], "control: the same text without a subrole")
        var parts = LarkParts.bare()
        parts.inList = [LarkConversation.text(Self.embedded, at: 0, subrole: subrole, frame: LarkReal.row(5))]
        let outcome = LarkPane.outcome(parts)
        #expect(!outcome.lines.contains { $0.contains(Self.embedded) }, "a text marked \(subrole) was taken: \(outcome.lines)")
        LarkPane.expectTranscript(outcome, "a text marked \(subrole) in the list")
    }

    @Test(arguments: leftOutSubroles)
    func aComposerWhoseOwnSubroleIsLeftOutTakesNothing(subrole: String) {
        LarkPane.expectTranscript(LarkPane.outcome(LarkParts.bare()), "control: a plain composer")
        var parts = LarkParts.bare()
        parts.composerSubrole = subrole
        LarkPane.expectNothing(LarkPane.outcome(parts), "a composer marked \(subrole)", because: LarkReason.leftOut)
    }

    @Test(arguments: ["AXLandmarkNavigation", "AXLandmarkComplementary", "AXTabPanel", "AXLandmarkBanner", "AXLandmarkSearch"])
    func aComposerInsideAPartThatIsLeftOutTakesNothing(subrole: String) {
        var parts = LarkParts.bare()
        parts.toolbarSubrole = subrole
        LarkPane.expectNothing(LarkPane.outcome(parts), "a composer under a \(subrole) group", because: LarkReason.leftOut)
        parts.toolbarSubrole = ""
        parts.columnSubrole = subrole
        LarkPane.expectNothing(LarkPane.outcome(parts), "a composer in a chat column marked \(subrole)", because: LarkReason.leftOut)
    }
}
