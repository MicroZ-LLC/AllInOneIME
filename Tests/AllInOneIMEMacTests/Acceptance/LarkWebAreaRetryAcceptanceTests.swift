import Foundation
import Testing

@Suite(.serialized)
struct LarkWebAreaRetryAcceptanceTests {
    typealias Pages = LarkWebAreaWaitAcceptanceTests.Pages
    typealias Report = WebViewApps079SelectionChild.Report

    static let pageA = LarkWebAreaWaitAcceptanceTests.pageA
    static let pageB = LarkWebAreaWaitAcceptanceTests.pageB
    static let populatedAt = 2.25
    static let privacyCeiling = 4.8

    static func other(_ depth: Int) -> [LarkNode] {
        LarkConversation.messageList(at: depth, ["Other: not this chat", "Other: nor this one"]) + LarkConversation.composer(at: depth)
    }

    static func topLevel(_ pages: Pages, web: Int) -> [Int] {
        let depth = pages.nodes[web].depth
        var found: [Int] = []
        var index = web + 1
        while index < pages.nodes.count, pages.nodes[index].depth > depth {
            if pages.nodes[index].depth == depth + 1 { found.append(index) }
            index += 1
        }
        return found
    }

    static func hiding(_ pages: Pages, web: Int, parts: [Int], until seconds: Double) -> [String] {
        let all = topLevel(pages, web: web)
        let kept = all.enumerated().filter { !parts.contains($0.offset) }.map { pages.name($0.element) }
        return ["children\t0.0\t\(pages.name(web))\t\(kept.joined(separator: ","))",
                "children\t\(seconds)\t\(pages.name(web))\t\(all.map { pages.name($0) }.joined(separator: ","))"]
    }

    static func emptyMessages(_ depth: Int) -> [LarkNode] {
        LarkConversation.messageList(at: depth, ["", "", "", ""]) + LarkConversation.composer(at: depth)
    }

    static func seconds(_ report: Report) -> Double { Double(report["frontSeconds"] ?? "") ?? .infinity }

    @Test func aWebAreaWhoseMessageBoxAppearsTwoSecondsAfterTheFocusIsReadWhenItAppears() throws {
        let pages = Pages(first: LarkWebAreaWaitAcceptanceTests.conversation(Self.pageB), second: Self.other)
        let control = try LarkWebAreaWaitAcceptanceTests.run(pages, script: ["focus\t0.25\t\(pages.name(pages.first))"])
        LarkWebAreaWaitAcceptanceTests.expectRead(control, Self.pageB, without: [], "control: the box is there from the start")
        let script = ["focus\t0.25\t\(pages.name(pages.first))"]
            + Self.hiding(pages, web: pages.first, parts: [1, 2], until: Self.populatedAt)
        let report = try LarkWebAreaWaitAcceptanceTests.run(pages, script: script)
        LarkWebAreaWaitAcceptanceTests.expectRead(report, Self.pageB, without: [], "the box joined the web area 2 s after the focus")
    }

    @Test func aWebAreaWhoseMessagesAreFilledInTwoSecondsAfterTheFocusIsReadWhenTheyAre() throws {
        let pages = Pages(first: Self.emptyMessages, second: Self.other)
        let focusing = "focus\t0.25\t\(pages.name(pages.first))"
        let filled = LarkWebAreaWaitAcceptanceTests.completing(pages, web: pages.first, texts: Self.pageB, at: Self.populatedAt)
        let report = try LarkWebAreaWaitAcceptanceTests.run(pages, script: [focusing] + filled)
        LarkWebAreaWaitAcceptanceTests.expectRead(report, Self.pageB, without: [], "the empty messages were filled in 2 s after the focus")
    }

    @Test func aWebAreaWhoseMessageListJoinsTwoSecondsAfterTheFocusIsReadWhenItDoes() throws {
        let pages = Pages(first: LarkWebAreaWaitAcceptanceTests.conversation(Self.pageB), second: Self.other)
        let script = ["focus\t0.25\t\(pages.name(pages.first))"] + Self.hiding(pages, web: pages.first, parts: [0], until: Self.populatedAt)
        let report = try LarkWebAreaWaitAcceptanceTests.run(pages, script: script)
        LarkWebAreaWaitAcceptanceTests.expectRead(report, Self.pageB, without: [], "the message list joined the web area 2 s after the focus")
    }

    @Test func aPageThatWasIncompleteAtItsFirstReadIsNeverUsedOnceTheFocusMovedToAnotherPage() throws {
        let pages = Pages(first: Self.emptyMessages, second: LarkWebAreaWaitAcceptanceTests.conversation(Self.pageB))
        let moving = ["focus\t0.25\t\(pages.name(pages.first))", "focus\t1.6\t\(pages.name(pages.second))"]
        let filled = LarkWebAreaWaitAcceptanceTests.completing(pages, web: pages.first, texts: Self.pageA, at: 1.9)
        let report = try LarkWebAreaWaitAcceptanceTests.run(pages, script: moving + filled)
        LarkWebAreaWaitAcceptanceTests.expectRead(report, Self.pageB, without: Self.pageA, "A was incomplete at its first read, then B took the focus")
    }

    enum Refused: String, CaseIterable, CustomTestStringConvertible {
        case navigationLandmark, unframedMessagesUnderAFramedBox, twoMessageBoxes, messageBoxWithoutTheFocus
        var testDescription: String { rawValue }

        var body: (Int) -> [LarkNode] {
            switch self {
            case .navigationLandmark: return { LarkConversation.navigation(at: $0) + LarkConversation.conversation(at: $0) }
            case .unframedMessagesUnderAFramedBox:
                return { LarkConversation.messageList(at: $0, frame: nil) + LarkConversation.composer(at: $0) }
            case .messageBoxWithoutTheFocus:
                return { LarkConversation.messageList(at: $0) + LarkConversation.composer(at: $0, focus: .none) }
            case .twoMessageBoxes:
                return { depth in
                    let second = [LarkConversation.group(at: depth, frame: LarkGeometry.box),
                                  LarkNode(depth: depth + 1, role: "AXTextArea", value: "Second box", frame: LarkGeometry.box)]
                    return LarkConversation.conversation(at: depth) + second
                }
            }
        }
    }

    @Test(arguments: Refused.allCases)
    func aFocusedWebAreaRefusedForPrivacyEndsTheReadWellBeforeTheWholeBudget(kind: Refused) throws {
        let clean = Pages(first: LarkWebAreaWaitAcceptanceTests.conversation(Self.pageB), second: Self.other)
        let control = try LarkWebAreaWaitAcceptanceTests.run(clean, script: ["focus\t0.25\t\(clean.name(clean.first))"])
        LarkWebAreaWaitAcceptanceTests.expectRead(control, Self.pageB, without: [], "control: the clean page")
        let pages = Pages(first: kind.body, second: Self.other)
        let report = try LarkWebAreaWaitAcceptanceTests.run(pages, script: ["focus\t0.25\t\(pages.name(pages.first))"])
        #expect(report["front"] != "read", "a page refused for privacy (\(kind.rawValue)) gave a conversation: \(report["frontText"] ?? "")")
        #expect(Self.seconds(report) < Self.privacyCeiling,
                "the read of a page refused for privacy (\(kind.rawValue)) took \(Self.seconds(report)) s, not under \(Self.privacyCeiling) s")
    }
}
