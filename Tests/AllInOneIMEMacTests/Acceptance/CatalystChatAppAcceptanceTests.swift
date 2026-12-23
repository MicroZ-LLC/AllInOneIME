import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized)
struct CatalystChatAppAcceptanceTests {
    @Test func theAppReadsMessagesForAReplyWithEveryMessageUnderItsSide() throws {
        let window = MessagesConversationAcceptanceTests.measured
        let read = try CatalystChatChild.read(window)
        #expect(read.messages == window.rows.upToTheNewestMessage.lines, "\(read)")
        #expect(read.latestIsYours, "\(read)")
        #expect(read.name == MessagesWindow.name, "\(read)")
    }

    @Test func theAppTakesTheTypingLanguageInMessagesFromTheWordsAlone() throws {
        typealias M = MessagesWindow
        let window = M(rows: [M.theirs("在吗"), M.mine("在的"), M.note("Today, 3:33 PM"), M.theirs("几点到"), M.mine("三点"), M.receipt("Delivered")])
        let read = try CatalystChatChild.read(window)
        #expect(read.typing?.split(whereSeparator: \.isWhitespace).map(String.init) == window.rows.words, "\(read)")
        #expect(MessagesTypingLanguageAcceptanceTests.language(of: read.typing) == .chinese, "\(read)")
        #expect(read.typingName == MessagesWindow.name, "\(read)")
    }

    @Test func theAppReadsWhatsAppForAReplyWithEveryMessageUnderItsSide() throws {
        let window = WhatsAppConversationAcceptanceTests.measured
        let read = try CatalystChatChild.read(window)
        #expect(read.messages == window.rows.lines, "\(read)")
        #expect(read.latestIsYours, "\(read)")
        #expect(read.name == WhatsAppWindow.name, "\(read)")
    }
}
