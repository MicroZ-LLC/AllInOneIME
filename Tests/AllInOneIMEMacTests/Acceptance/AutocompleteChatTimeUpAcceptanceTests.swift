import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

struct AutocompleteChatTimeUpAcceptanceTests {
    typealias Trees = ChatTrees

    static func wrongs(_ read: [ChatTranscript.Message], full: [ChatTranscript.Message]) -> String? {
        guard Trees.isSuffix(read.map(\.text), of: full.map(\.text)) else { return "no whole newest messages: \(read.map(\.text))" }
        for (message, whole) in zip(read, full.suffix(read.count)) where ![.unknown, whole.speaker].contains(message.speaker) {
            return "\(message.text) by \(message.speaker), not \(whole.speaker)"
        }
        return nil
    }

    @Test(arguments: ChatTrees.recorded, SpentTree.End.allCases)
    func p26_whicheverCallTheTimeEndsAtOnlyWholeNewestMessagesCome(recorded: ChatTrees.Recorded, end: SpentTree.End) throws {
        let tree = try recorded.tree()
        let field = try #require(tree.focused)
        let counted = SpentTree(tree: tree)
        let full = Trees.read(counted, app: recorded.app, focused: field)
        try #require(full.count >= 2, "premise: \(full.map(\.text))")
        var wrong: [String] = [], sizes: Set<Int> = []
        for stop in 1...counted.calls.made {
            let read = Trees.read(SpentTree(tree: tree, stopsAt: stop, end: end), app: recorded.app, focused: field)
            sizes.insert(read.count)
            if let how = Self.wrongs(read, full: full) { wrong.append("call \(stop) (\(counted.calls.log[stop - 1])): \(how)") }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of \(counted.calls.made), the first: \(wrong.first ?? "")")
        #expect(sizes.isSuperset(of: [0] + Array((recorded.isNative ? 3 : 1)..<full.count)), "premise: each number of messages came out somewhere: \(sizes.sorted())")
    }

    @Test(arguments: ChatTrees.recorded, SpentTree.End.allCases)
    func p26_oneCallNotAnsweredLeavesNoGapAndNoHole(recorded: ChatTrees.Recorded, end: SpentTree.End) throws {
        let tree = try recorded.tree()
        let field = try #require(tree.focused)
        let counted = SpentTree(tree: tree)
        let full = Trees.read(counted, app: recorded.app, focused: field)
        var wrong: [String] = []
        for stop in 1...counted.calls.made {
            let read = Trees.read(SpentTree(tree: tree, stopsAt: stop, end: end, onlyOnce: true), app: recorded.app, focused: field)
            if let how = Self.wrongs(read, full: full) { wrong.append("call \(stop) (\(counted.calls.log[stop - 1])): \(how)") }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of \(counted.calls.made), the first: \(wrong.first ?? "")")
    }

    static func element(saying text: String, in tree: FixtureTree) throws -> Int {
        try #require(tree.nodes.indices.first { tree.nodes[$0].strings[kAXValueAttribute] == text }, "premise: no \(text)")
    }

    @Test func p26_aTextNotToldLeavesItsMessageOutAndNoOlderOneComes() throws {
        var tree = Trees.channel(Trees.threeSaid)
        tree.leaveUnanswered(kAXValueAttribute, of: try Self.element(saying: "Second example words", in: tree))
        #expect(try Trees.texts(tree) == [Trees.threeSaid[2].line])
    }

    @Test func p26_aTextToldTooLateLeavesItsMessageOutAndNoOlderOneComes() throws {
        var tree = Trees.channel(Trees.threeSaid)
        tree.runOutOfTime(at: kAXValueAttribute, of: try Self.element(saying: "10:03 AM", in: tree))
        #expect(try Trees.texts(tree) == [Trees.threeSaid[2].line])
    }

    @Test(arguments: ["Third example words", "10:05 AM"])
    func p26_theOnlyMessageReadIsLeftOutWhenAPartOfItIsMissing(part: String) throws {
        var tree = Trees.channel(Trees.threeSaid)
        tree.leaveUnanswered(kAXValueAttribute, of: try Self.element(saying: part, in: tree))
        #expect(try Trees.texts(tree).isEmpty)
    }

    @Test func p26_oneMessageOf1000CharactersStaysWithItsLast700() throws {
        let long = (0..<250).map { String(format: "%03d ", $0) }.joined().trimmingCharacters(in: .whitespaces)
        let said = [Trees.threeSaid[0], Trees.Said(Trees.slackID(2), "Bob Sample", "10:03 AM", long)]
        let read = try Trees.texts(Trees.channel(said))
        #expect(read == [String(said[1].line.suffix(700))], "\(read.map(\.count))")
    }

    @Test func p26_aLongOlderMessageIsLeftOutWhole() throws {
        let said = [Trees.threeSaid[0], Trees.Said(Trees.slackID(2), "Bob Sample", "10:03 AM", String(repeating: "long ", count: 200)),
                    Trees.threeSaid[2]]
        #expect(try Trees.texts(Trees.channel(said)) == [said[2].line])
    }

    @Test(arguments: SpentTree.End.allCases)
    func p26_theLogCanSayThatTheTimeEndedTheRead(end: SpentTree.End) throws {
        let tree = Trees.channel(Trees.threeSaid)
        let field = try #require(tree.focused)
        func endedByTime(_ tree: SpentTree) -> Bool {
            var walk = ConversationWalk(tree: tree, characters: Autocomplete.messagesRead)
            _ = walk.lastMessages(above: field)
            return walk.endedByTime
        }
        let counted = SpentTree(tree: tree)
        #expect(!endedByTime(counted), "a read that ended by itself")
        #expect(endedByTime(SpentTree(tree: tree, stopsAt: counted.calls.made / 2, end: end)) == (end == .timeIsUp))
    }
}
