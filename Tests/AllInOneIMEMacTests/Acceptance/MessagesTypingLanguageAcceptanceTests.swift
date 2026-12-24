import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

struct MessagesTypingLanguageAcceptanceTests {
    typealias W = MessagesWindow

    static let measured = MessagesConversationAcceptanceTests.measured

    static func language(of messages: String?) -> Language? {
        AutoLanguage.decide(before: nil, remembered: nil, messages: messages, among: [.english, .chinese])
    }

    static func everythingShown(_ rows: [ChatRow]) -> String { rows.map(\.told).joined(separator: "\n") }

    @Test(arguments: [0, 90, 320] as [CGFloat])
    func m4_onlyTheWordsOfTheMessagesCount(sidebar: CGFloat) throws {
        let words = try W(sidebar: sidebar, rows: Self.measured.rows).typingWords()
        #expect(words.filter { $0 != "example.com/ab" } == [
            "Yes", "Thank", "you", "Can", "we", "meet", "today", "Sure", "Good", "morning", "Morning", "to", "you", "Is", "the", "room", "free",
            "at", "noon", "now", "Let", "me", "look", "It", "is", "Great", "See", "you", "there",
        ])
    }

    @Test func m4_aChineseConversationOnAnEnglishSystemGivesChinese() throws {
        let rows = [
            W.theirs("在吗"), W.mine("在的"), W.note("Today, 3:33 PM"), W.theirs("几点到"), W.mine("三点"), W.receipt("Delivered"),
            W.note("Anna Brown has notifications silenced"),
        ]
        #expect(Self.language(of: Self.everythingShown(rows)) == .english, "premise: names, times and notes outweigh the words")
        #expect(Self.language(of: try W(rows: rows).element.typing(in: W.app).messages) == .chinese)
    }

    @Test func m4_anEnglishConversationOnAChineseSystemGivesEnglish() throws {
        let theirs = { W.theirs($0, from: "王安", at: "下午3:33") }, mine = { W.mine($0, from: "你的 iMessage 信息", at: "下午3:33") }
        let rows = [theirs("Shall we go"), mine("Yes please"), W.note("今天 下午3:33"), theirs("Good"), mine("See you"), W.receipt("已送达")]
        #expect(Self.language(of: Self.everythingShown(rows)) == .chinese, "premise: names, times and notes outweigh the words")
        #expect(Self.language(of: try W(rows: rows).element.typing(in: W.app).messages) == .english)
    }

    @Test(arguments: [0, 320] as [CGFloat])
    func m4_aChatWithoutWordsHasNothingForTheTypingLanguage(sidebar: CGFloat) throws {
        let links = [W.link(W.theirs("example.com/ab")), W.link(W.mine("example.com/cd")), W.link(W.theirs("example.com/ef"))]
        for rows in [links + MessagesConversationAcceptanceTests.notes, links, MessagesConversationAcceptanceTests.notes] {
            let messages = try W(sidebar: sidebar, rows: rows).element.typing(in: W.app).messages ?? ""
            #expect(messages.split(whereSeparator: \.isWhitespace).filter { !$0.hasPrefix("example.com/") } == [])
        }
    }

    @Test func m7_aLongConversationGivesTheWordsOfItsNewestMessages() throws {
        let rows = (1...60).map { $0 % 2 == 0 ? W.mine("This is answer number \($0)") : W.theirs("This is question number \($0)") }
        let messages = try #require(try W(rows: rows + [W.receipt("Delivered")]).element.typing(in: W.app).messages)
        #expect(messages.count == AutoLanguage.scanned)
        let words = messages.split(whereSeparator: \.isWhitespace).dropFirst().map(String.init)
        #expect(words == rows.words.suffix(words.count))
    }
}
