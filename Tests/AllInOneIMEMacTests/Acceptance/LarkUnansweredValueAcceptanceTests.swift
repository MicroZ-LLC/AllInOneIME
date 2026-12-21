import Foundation
import Testing

@Suite(.serialized)
struct LarkUnansweredValueAcceptanceTests {
    typealias Report = LarkRun.Report

    static let messages = LarkConversation.messages

    enum Read: String, CaseIterable, CustomTestStringConvertible {
        case role, subrole, children
        var testDescription: String { rawValue }
    }

    enum Where: String, CaseIterable, CustomTestStringConvertible {
        case list, messageGroup, messageText, boxAround, toolbarAbove, column
        var testDescription: String { rawValue }

        func element(in tree: LarkTree) -> Int {
            let text = tree.index(of: LarkConversation.messages[0]) ?? 0
            let composer = tree.focused
            let box = tree.parents[composer] ?? 0
            switch self {
            case .messageText: return text
            case .messageGroup: return tree.parents[text] ?? 0
            case .list: return tree.parents[tree.parents[text] ?? 0] ?? 0
            case .boxAround: return box
            case .toolbarAbove: return tree.parents[box] ?? 0
            case .column: return tree.parents[tree.parents[box] ?? 0] ?? 0
            }
        }
    }

    static func watched(_ read: Read, _ place: Where, _ tree: LarkTree) -> LarkWatchedTree {
        let element = place.element(in: tree)
        switch read {
        case .role: return LarkWatchedTree(base: tree, unansweredRoles: [element])
        case .subrole: return LarkWatchedTree(base: tree, unansweredSubroles: [element])
        case .children: return LarkWatchedTree(base: tree, unansweredChildren: [element])
        }
    }

    @Test(arguments: Read.allCases, Where.allCases)
    func aRoleSubroleOrChildrenReadNotAnsweredWithTimeLeftMeansNothingNowForTheReasonARead(read: Read, place: Where) {
        if read == .children, place == .messageText { return }
        let tree = LarkTree.bare()
        let control = LarkPane.outcome(LarkWatchedTree(base: tree), focused: tree.focused)
        #expect(control.lines == LarkConversation.transcript, "control: every read answered gave \(control.lines)")
        let outcome = LarkPane.outcome(Self.watched(read, place, tree), focused: tree.focused)
        LarkPane.expectNothing(outcome, "the \(read.rawValue) read of \(place.rawValue) was not answered", because: LarkReason.unanswered)
    }

    @Test func aMessageValueNotAnsweredWithTimeLeftMakesTheWholeReadTakeNothing() throws {
        let tree = LarkTree.bare()
        let newest = try #require(tree.index(of: Self.messages[3]))
        let outcome = LarkPane.outcome(LarkWatchedTree(base: tree, unansweredValues: [newest]), focused: tree.focused)
        LarkPane.expectNothing(outcome, "the newest value was not answered", because: LarkReason.unanswered)
        #expect(outcome.cutShort == true, "the walk was not marked cut short")
    }

    @Test(arguments: [["", "", "", ""], [LarkPages.stale, "", "", ""], ["Kept", "   ", "Kept too", "Kept three"]])
    func messagesThatTellNoTextYetMeanNothingIsTakenAndNeverTheOnesThatDo(texts: [String]) {
        let outcome = LarkPane.outcome(LarkPages.answers(texts))
        LarkPane.expectNothing(outcome, "messages \(texts)", because: LarkReason.noText)
        LarkPane.expectTranscript(LarkPane.outcome(LarkPages.answers(["One", "Two", "Three", "Four"])), "control: every message has text", ["One", "Two", "Three", "Four"])
    }

    static func run(_ failures: (LarkPages) -> [String]) throws -> Report {
        let pages = LarkPages(LarkParts.bare(), LarkPages.answers(["Other: not this chat"]))
        return try pages.run(["focus\t0.25\t\(pages.composer(0))"] + failures(pages))
    }

    @Test func aMessageValueThatFailsOnceIsReadAgainAndTheWholeConversationIsGiven() throws {
        let control = try Self.run { _ in [] }
        LarkRun.expectRead(control, Self.messages, "control: no value fails")
        let report = try Self.run { ["fail\t0.0\t\($0.name(($0.messages(0).last ?? 0)))\t1"] }
        LarkRun.expectRead(report, Self.messages, "the newest value failed once")
    }

    @Test func aMessageValueThatFailsEveryTimeNeverGivesAConversationAndTheReadEndsWithTheBudget() throws {
        let report = try Self.run { ["fail\t0.0\t\($0.name(($0.messages(0).last ?? 0)))\t-1"] }
        let text = report["frontText"] ?? ""
        for message in Self.messages { #expect(!text.contains(message), "a conversation was given though a value never answered: \(text)") }
        let seconds = LarkRun.seconds(report)
        #expect(seconds > 4.5 && seconds < 14, "the read ended after \(seconds) s, not when the 6 s budget did")
    }

    enum Transient: String, CaseIterable, CustomTestStringConvertible {
        case listChildren, messageRole, columnSubrole
        var testDescription: String { rawValue }
    }

    @Test(arguments: Transient.allCases)
    func aStructuralReadThatFailsOnceIsDoneAgainAndTheWholeConversationIsGiven(kind: Transient) throws {
        let control = try Self.run { _ in [] }
        LarkRun.expectRead(control, LarkConversation.transcript, "control: nothing fails")
        let report = try Self.run { pages in
            let tree = LarkTree(pages.nodes)
            let list = pages.list(0)
            let group = pages.messages(0)[0] - 1
            let column = tree.parents[list] ?? 0
            switch kind {
            case .listChildren: return ["failattr\t0.0\t\(pages.name(list))\tAXChildren\t1"]
            case .messageRole: return ["failattr\t0.0\t\(pages.name(group))\tAXRole\t1"]
            case .columnSubrole: return ["failattr\t0.0\t\(pages.name(column))\tAXSubrole\t1"]
            }
        }
        LarkRun.expectRead(report, LarkConversation.transcript, "a \(kind.rawValue) read failed once")
    }
}
