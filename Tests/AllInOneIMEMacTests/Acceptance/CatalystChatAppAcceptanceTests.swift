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

    @Test func theAppTakesTheTypingLanguageInWhatsAppFromWhatPeopleWrote() throws {
        typealias Texts = WhatsAppTypedWordsAcceptanceTests
        for (texts, language) in [(Texts.chinese, Language.chinese), (Texts.english, .english)] {
            let read = try CatalystChatChild.read(WhatsAppWindow(rows: Texts.chat(texts)))
            #expect(read.typing.map(Texts.words) == texts.flatMap { Texts.words($0) + Texts.words(WhatsAppWindow.date) }, "\(read)")
            #expect(MessagesTypingLanguageAcceptanceTests.language(of: read.typing) == language, "\(read)")
        }
    }

    @Test func theAppReadsWhatsAppForAReplyWithEveryMessageUnderItsSide() throws {
        let window = WhatsAppConversationAcceptanceTests.measured
        let read = try CatalystChatChild.read(window)
        #expect(read.messages == window.rows.lines, "\(read)")
        #expect(read.latestIsYours, "\(read)")
        #expect(read.name == WhatsAppWindow.name, "\(read)")
    }

    @Test func theAppTakesTheNotesOfWhatsAppForNoMessages() throws {
        let window = WhatsAppNotesAcceptanceTests.measured
        let read = try CatalystChatChild.read(window)
        #expect(read.messages == window.rows.upToTheNewestMessage.lines, "\(read)")
        #expect(read.latestIsYours, "\(read)")
        #expect(read.typing == WhatsAppNotesAcceptanceTests.typed(window.rows), "\(read)")
        for notes in [WhatsAppNotesAcceptanceTests.notes, [WhatsAppNotesAcceptanceTests.encrypted]] {
            let empty = try CatalystChatChild.read(WhatsAppWindow(rows: notes))
            #expect(empty.messages.isEmpty, "\(empty)")
            #expect(empty.typing == nil, "\(empty)")
        }
    }

    @Test(arguments: CatalystShortChatAcceptanceTests.App.allCases)
    func theAppReadsAChatOfOneMessageHoweverLongItIs(app: CatalystShortChatAcceptanceTests.App) throws {
        for words in ["Shall we meet", CatalystShortChatAcceptanceTests.long] {
            let message = app.message(words, mine: false)
            let read = try CatalystChatChild.read(app.window([message]))
            #expect(read.messages == [message.told], "\(read)")
            #expect(read.typing == String(app.typed(message).suffix(AutoLanguage.scanned)), "\(read)")
        }
    }

    @Test(arguments: [1, 2, 5] as [Int32])
    func theFirstReplyAfterAStartHasTheWholeChatThoughTheAppCanNotAnswerAtOnce(unanswered: Int32) throws {
        let whatsApp = WhatsAppConversationAcceptanceTests.measured, messages = MessagesConversationAcceptanceTests.measured
        let first = try CatalystChatChild.read(whatsApp, unanswered: unanswered)
        #expect(first.messages == whatsApp.rows.lines, "\(first)")
        let other = try CatalystChatChild.read(messages, unanswered: unanswered)
        #expect(other.messages == messages.rows.upToTheNewestMessage.lines, "\(other)")
    }

    @Test func anAppThatNeverTellsItsFieldIsLeftWhenTheTimeIsOver() throws {
        let read = try CatalystChatChild.read(WhatsAppConversationAcceptanceTests.measured, unanswered: -1)
        #expect(read.messages.isEmpty, "\(read)")
        #expect(read.refusal != nil, "\(read)")
        #expect(read.seconds <= read.budget + 0.101, "left after \(read.seconds) s")
    }
}
