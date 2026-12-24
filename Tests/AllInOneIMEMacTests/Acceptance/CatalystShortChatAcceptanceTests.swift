import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

struct CatalystShortChatAcceptanceTests {
    typealias M = MessagesWindow
    typealias A = WhatsAppWindow

    enum App: String, CaseIterable, CustomTestStringConvertible, Sendable {
        case messages = "Messages", whatsApp = "WhatsApp"

        var testDescription: String { rawValue }
        var note: ChatRow { self == .messages ? M.note("Today, 3:33 PM") : A.day("Mon, Dec. 21") }
        func message(_ words: String, mine: Bool) -> ChatRow {
            switch self {
            case .messages: mine ? M.mine(words) : M.theirs(words)
            case .whatsApp: mine ? A.mine(words) : A.theirs(words)
            }
        }
        func window(_ rows: [ChatRow]) -> any ChatWindow { self == .messages ? M(rows: rows) : A(rows: rows) }
        func typed(_ row: ChatRow) -> String { self == .messages ? row.words : row.typedInWhatsApp }
    }

    static let long = String(repeating: "今天晚上一起吃饭吧", count: 30)

    static func words(_ text: String) -> [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }

    @Test(arguments: App.allCases, [true, false])
    func aChatOfOneMessageIsRead(app: App, mine: Bool) throws {
        let message = app.message("Shall we meet", mine: mine)
        for rows in [[message], [app.note, message], [message, app.note]] {
            let window = app.window(rows)
            #expect(try window.reply().messages == rows.upToTheNewestMessage.map(\.told))
            #expect(try window.typingWords() == Self.words(app.typed(message)))
        }
    }

    @Test(arguments: App.allCases, [true, false])
    func aChatOfTwoMessagesIsReadUnderItsSides(app: App, mine: Bool) throws {
        let rows = [app.message("Shall we meet", mine: !mine), app.message("Yes please", mine: mine)]
        let read = try app.window(rows).reply()
        #expect(read.messages == rows.lines)
        #expect(read.latestIsYours == mine, "\(read.messages)")
        #expect(try app.window(rows).typingWords() == rows.flatMap { Self.words(app.typed($0)) })
        let oneSide = ["Shall we meet", "Are you there"].map { app.message($0, mine: mine) }
        #expect(try app.window(oneSide).reply().messages == oneSide.map(\.told))
    }

    @Test(arguments: App.allCases, [true, false])
    func theTypingLanguageIsTakenFromANewestMessageLongerThanItsRead(app: App, mine: Bool) throws {
        let newest = app.message(Self.long, mine: mine), typed = app.typed(newest)
        #expect(typed.count > AutoLanguage.scanned, "premise: the message is longer than the read")
        let before = [app.message("Shall we meet", mine: true), app.message("Yes please", mine: false), app.message("Good", mine: true)]
        for rows in [[newest], before + [newest]] {
            let messages = try app.window(rows).element.typing(in: type(of: app.window(rows)).app).messages
            #expect(messages == String(typed.suffix(AutoLanguage.scanned)))
            #expect(MessagesTypingLanguageAcceptanceTests.language(of: messages) == .chinese)
        }
    }

    @Test(arguments: App.allCases, [true, false])
    func aNewestMessageLongerThanAReplysReadIsGivenWhole(app: App, mine: Bool) throws {
        let words = (1...900).map { "word\($0)" }.joined(separator: " "), newest = app.message(words, mine: mine)
        #expect(words.count > ReplyContext.Limits.message, "premise: the message is longer than the read")
        #expect(try app.window([newest]).reply().messages == [newest.told])
        #expect(try app.window([app.message("Shall we meet", mine: true), newest]).reply().messages.last?.hasSuffix(newest.told) == true)
    }

    @Test(arguments: CatalystChatOtherAppsAcceptanceTests.others)
    func inEveryOtherAppFewerThanThreeTextsAreNoConversation(app: String?) throws {
        let rows = [A.theirs("Shall we meet"), A.mine("Yes please"), A.theirs("Good")]
        for count in 1...2 {
            let element = A(rows: Array(rows.prefix(count))).element
            #expect(try element.reply(in: app) == nil)
            #expect(try element.typing(in: app).messages == nil)
        }
        let told = rows.map(\.told)
        #expect(try A(rows: rows).element.reply(in: app) == .conversation(name: A.name, messages: told, rows: false))
        #expect(try A(rows: rows).element.typing(in: app).messages == String(told.joined(separator: "\n").suffix(AutoLanguage.scanned)))
        #expect(try A(rows: rows + [A.mine(Self.long)]).element.typing(in: app).messages == nil)
    }

    @Test(arguments: ["AXTable", "AXList", "AXOutline"], App.allCases)
    func anotherListInTheseAppsStillNeedsThreeTexts(role: String, app: App) throws {
        let texts = CatalystChatOtherAppsAcceptanceTests.texts([(622, 120), (1100, 120), (622, 120)])
        for count in 1...3 {
            let element = switch app {
            case .messages: M(rows: [], realList: .list(role, M(rows: []).pane, Array(texts.prefix(count)))).element
            case .whatsApp: A(rows: [], realList: .list(role, A(rows: []).pane, Array(texts.prefix(count)))).element
            }
            let id = app == .messages ? M.app : A.app
            #expect(try (element.reply(in: id) == nil) == (count < 3))
            #expect(try (element.typing(in: id).messages == nil) == (count < 3))
        }
    }
}
