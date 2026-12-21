import AllInOneIMECore
import CoreGraphics
import Testing

struct LarkWebAreaOverlayAcceptanceTests {
    static let messages = LarkConversation.messages
    static let forward = "Forward to Gus Example, Hana Example?"
    static let toast = "Hana Example: are you free at 3?"
    static let aboveBox = CGRect(x: 350, y: 150, width: 400, height: 20)
    static let toastFrame = CGRect(x: 700, y: 20, width: 300, height: 20)

    enum Placement: String, CaseIterable, CustomTestStringConvertible {
        case beforeTheMessages, afterTheComposer
        var testDescription: String { rawValue }
    }

    struct Marked: CustomTestStringConvertible {
        let subrole: String
        let placement: Placement
        var testDescription: String { "\(subrole) \(placement.rawValue)" }
    }

    static func marked(_ subrole: String, _ text: String, _ frame: CGRect) -> [LarkNode] {
        [LarkNode(depth: 11, role: "AXGroup", subrole: subrole, frame: frame), LarkConversation.text(text, at: 12, frame: frame)]
    }

    static func page(_ extra: [LarkNode], _ placement: Placement) -> [LarkNode] {
        placement == .beforeTheMessages ? extra + LarkConversation.conversation(at: 11) : LarkConversation.conversation(at: 11) + extra
    }

    static func control(_ line: Int = #line) {
        let lines = LarkPane.read(LarkConversation.conversation(at: 11)).lines
        #expect(lines == messages, "control: the page without the extra part gave \(lines) (line \(line))")
    }

    @Test(arguments: ["AXApplicationAlertDialog", "AXApplicationDialog", "AXLandmarkComplementary", "AXTabPanel"])
    func aPaneOrDialogMarkedAsBesideTheChatMakesTheWholePageTakeNothing(subrole: String) {
        Self.control()
        let (lines, source) = LarkPane.read(Self.page(Self.marked(subrole, Self.forward, Self.aboveBox), .afterTheComposer))
        #expect(lines.isEmpty && source == nil, "a page holding a \(subrole) gave \(lines)")
        #expect(!lines.contains { $0.contains(Self.forward) }, "text of a \(subrole) was taken: \(lines)")
    }

    static let overlays = ["AXApplicationAlert", "AXApplicationStatus", "AXUserInterfaceTooltip", "AXLandmarkBanner", "AXLandmarkSearch"]
        .flatMap { subrole in Placement.allCases.map { Marked(subrole: subrole, placement: $0) } }

    @Test(arguments: overlays)
    func textInsideAnAlertStatusTooltipBannerOrSearchIsLeftOutAndTheMessagesAreTaken(case marked: Marked) {
        Self.control()
        let extra = Self.marked(marked.subrole, Self.toast, Self.toastFrame)
        let (lines, source) = LarkPane.read(Self.page(extra, marked.placement))
        #expect(!lines.contains { $0.contains(Self.toast) }, "the text of a \(marked.testDescription) was taken: \(lines)")
        #expect(source != nil && lines == Self.messages, "a page with a \(marked.testDescription) gave \(lines)")
    }

    @Test(arguments: [CGRect(x: 400, y: 100, width: 0, height: 20), CGRect(x: 300, y: 100, width: 500, height: 0)])
    func aTextWithZeroWidthOrZeroHeightIsLeftOutAndTheMessagesAreTaken(frame: CGRect) {
        Self.control()
        let extra = [LarkConversation.group(at: 11), LarkConversation.text("Empty frame: not-a-message", at: 12, frame: frame)]
        let (lines, source) = LarkPane.read(Self.page(extra, .beforeTheMessages))
        #expect(!lines.contains { $0.contains("Empty frame") }, "a text with the frame \(frame) was taken: \(lines)")
        #expect(source != nil && lines == Self.messages, "a page with a text framed \(frame) gave \(lines)")
    }

    @Test(arguments: [CGRect(x: 300, y: 500, width: 500, height: 0), CGRect(x: 300, y: 500, width: 0, height: 40)])
    func aMessageBoxWithZeroHeightOrZeroWidthCountsAsHavingNoFrameAndTakesNothing(box: CGRect) {
        Self.control()
        let body = LarkConversation.messageList(at: 11) + LarkConversation.composer(at: 11, frame: box)
        let (lines, source) = LarkPane.read(body)
        #expect(lines.isEmpty && source == nil, "a message box framed \(box) gave \(lines)")
    }
}
