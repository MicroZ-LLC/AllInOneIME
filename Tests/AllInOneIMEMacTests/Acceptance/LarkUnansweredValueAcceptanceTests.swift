import Foundation
import Testing

@Suite(.serialized)
struct LarkUnansweredValueAcceptanceTests {
    typealias Report = WebViewApps079SelectionChild.Report
    typealias Pages = LarkWebAreaWaitAcceptanceTests.Pages

    static let messages = LarkConversation.messages
    static let unansweredReason = "a read in the page was not answered yet"

    static func cutShort(_ walk: some Any) -> Bool? { Mirror(reflecting: walk).descendant("cutShort") as? Bool }

    @Test func aMessageValueNotAnsweredWithTimeLeftMakesTheWholeReadTakeNothing() throws {
        let tree = LarkTree(LarkConversation.window(around: LarkConversation.conversation(at: 11)))
        let control = LarkWebAreaTimeAcceptanceTests.read(LarkWatchedTree(base: tree))
        #expect(control.lines == Self.messages, "control: every value answered gave \(control.lines)")
        let newest = try #require(tree.nodes.lastIndex { $0.value == Self.messages[3] })
        let watched = LarkWatchedTree(base: tree, unansweredValues: [newest])
        var walk = ConversationWalk(tree: watched, characters: LarkPane.characters, elements: 6000)
        let source = walk.source(above: watched.focused)
        #expect(source == nil, "the newest value was not answered, yet the read gave \(String(describing: source))")
        let outcome = LarkWebAreaTimeAcceptanceTests.read(watched)
        #expect(outcome.lines.isEmpty && outcome.source == nil, "the newest value was not answered, yet lines were taken: \(outcome.lines)")
        #expect(LarkPane.taken(outcome.lines, from: Self.messages).isEmpty, "messages were taken: \(outcome.lines)")
        #expect(outcome.refusal == Self.unansweredReason, "the reason was \(outcome.refusal ?? "none")")
        #expect(Self.cutShort(walk) == true, "the walk was not marked cut short")
    }

    @Test func aMessageToldEmptyIsSkippedAndTheOthersAreTaken() {
        let texts = [Self.messages[0], "   ", Self.messages[2], Self.messages[3]]
        let body = LarkConversation.messageList(at: 11, texts) + LarkConversation.composer(at: 11)
        let (lines, source) = LarkPane.read(body)
        #expect(source != nil && lines == [Self.messages[0], Self.messages[2], Self.messages[3]], "a message told empty: the read gave \(lines)")
    }

    static func run(failures: [String]) throws -> (report: Report, newest: String) {
        let pages = Pages(first: LarkWebAreaWaitAcceptanceTests.conversation(Self.messages), second: LarkWebAreaRetryAcceptanceTests.other)
        let newest = try #require(pages.texts(in: pages.first).last)
        let script = ["focus\t0.25\t\(pages.name(pages.first))"] + failures.map { "fail\t0.0\t\(pages.name(newest))\t\($0)" }
        return (try LarkWebAreaWaitAcceptanceTests.run(pages, script: script), pages.name(newest))
    }

    @Test func aMessageValueThatFailsOnceIsReadAgainAndTheWholeConversationIsGiven() throws {
        let control = try Self.run(failures: []).report
        LarkWebAreaWaitAcceptanceTests.expectRead(control, Self.messages, without: [], "control: no value fails")
        let report = try Self.run(failures: ["1"]).report
        LarkWebAreaWaitAcceptanceTests.expectRead(report, Self.messages, without: [], "the newest value failed once")
    }

    @Test func aMessageValueThatFailsEveryTimeNeverGivesAConversationAndTheReadEndsWithTheBudget() throws {
        let control = try Self.run(failures: []).report
        LarkWebAreaWaitAcceptanceTests.expectRead(control, Self.messages, without: [], "control: no value fails")
        let report = try Self.run(failures: ["-1"]).report
        let text = report["frontText"] ?? ""
        for message in Self.messages { #expect(!text.contains(message), "a conversation was given though a value never answered: \(text)") }
        #expect(report["front"] != "read" || text.isEmpty, "the read gave \(report["front"] ?? "?"): \(text)")
        let seconds = LarkWebAreaRetryAcceptanceTests.seconds(report)
        #expect(seconds > 4.5 && seconds < 14, "the read ended after \(seconds) s, not when the 6 s budget did")
    }
}
