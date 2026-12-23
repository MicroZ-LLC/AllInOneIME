import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

@Suite(.serialized)
struct OnlyYouHaveWrittenAcceptanceTests {
    typealias M = MessagesWindow
    typealias A = WhatsAppWindow
    typealias App = CatalystShortChatAcceptanceTests.App

    static let followUp = "The latest message in <window> is the user's own: write 3 follow-ups to it"
    static let texts = ["Shall we meet at noon", "I am at the door", "See you there"]

    static func opening(_ app: App) -> [ChatRow] {
        app == .messages ? [M.note("Today, 3:33 PM")] : [A.note("Messages and calls are end-to-end encrypted"), A.day("Mon, Dec. 21")]
    }

    static func below(_ app: App, mine: Bool) -> [ChatRow] {
        switch app {
        case .messages: (mine ? [M.receipt("Delivered")] : []) + [M.note("Anna Brown has notifications silenced")]
        case .whatsApp: [A.day("Tue, Dec. 22"), A.note("Ben left", as: "AXStaticText").wide(80)]
        }
    }

    static func written(_ app: App, _ count: Int, mine: Bool) -> [ChatRow] { texts.prefix(count).map { app.message($0, mine: mine) } }

    @Test(arguments: App.allCases, [1, 3])
    func whereOnlyYouHaveWrittenAReplyIsAFollowUp(app: App, count: Int) throws {
        let rows = Self.opening(app) + Self.written(app, count, mine: true)
        for below in [[], Self.below(app, mine: true)] {
            let read = try CatalystChatChild.read(app.window(rows + below))
            #expect(read.messages == rows.map(\.told), "the lines stay without labels: \(read)")
            #expect(read.latestIsYours, "\(read)")
            #expect(read.request?.contains(Self.followUp) == true, "the request: \(read.request ?? "none")")
        }
    }

    @Test(arguments: App.allCases, [1, 3])
    func whereOnlyTheyHaveWrittenAReplyIsNoFollowUp(app: App, count: Int) throws {
        let rows = Self.opening(app) + Self.written(app, count, mine: false)
        for below in [[], Self.below(app, mine: false)] {
            let read = try CatalystChatChild.read(app.window(rows + below))
            #expect(read.messages == rows.map(\.told), "\(read)")
            #expect(!read.latestIsYours, "\(read)")
            #expect(read.request?.contains(Self.texts[count - 1]) == true, "premise: the chat goes along: \(read.request ?? "none")")
            #expect(read.request?.contains(Self.followUp) == false, "the request: \(read.request ?? "none")")
        }
    }

    @Test(arguments: App.allCases, [true, false])
    func whereBothHaveWrittenTheNewestMessageDecidesAsBefore(app: App, mine: Bool) throws {
        let rows = Self.opening(app) + [app.message("Good morning", mine: !mine), app.message("Shall we meet at noon", mine: mine)]
        for below in [[], Self.below(app, mine: mine)] {
            let read = try CatalystChatChild.read(app.window(rows + below))
            #expect(read.messages == rows.lines, "\(read)")
            #expect(read.latestIsYours == mine, "\(read)")
            #expect(read.request?.contains(Self.followUp) == mine, "the request: \(read.request ?? "none")")
        }
    }

    @Test(arguments: App.allCases)
    func anotherChatAppWithAListThatOnlyLooksLikeItTellsNothing(app: App) throws {
        let rows = Self.opening(app) + Self.written(app, 3, mine: true)
        let told = app == .messages ? rows.map { $0.kind == .message ? M.link($0) : $0 } : rows
        let read = try CatalystChatChild.read(app.window(told), in: "ru.keepcoder.Telegram")
        #expect(read.request?.contains(Self.texts[2]) == true, "premise: the chat goes along: \(read)")
        #expect(!read.latestIsYours, "\(read)")
        #expect(read.request?.contains(Self.followUp) == false, "the request: \(read.request ?? "none")")
    }
}

struct WhoseTheNewestMessageIsAcceptanceTests {
    typealias M = MessagesWindow
    typealias A = WhatsAppWindow
    typealias App = CatalystShortChatAcceptanceTests.App
    typealias Written = OnlyYouHaveWrittenAcceptanceTests

    static func isYours(_ rows: [ChatRow], in app: App) throws -> Bool {
        try app.window(rows).element.newestIsYours(in: app == .messages ? M.app : A.app)
    }

    @Test(arguments: App.allCases, [true, false])
    func theNewestMessageDecidesWhateverStandsAroundIt(app: App, mine: Bool) throws {
        let opening = Written.opening(app), below = Written.below(app, mine: mine)
        let both = [app.message("Good", mine: !mine), app.message("Yes", mine: mine)]
        for messages in [Written.written(app, 1, mine: mine), Written.written(app, 3, mine: mine), both] {
            for rows in [messages, opening + messages, messages + below, opening + messages + below] {
                #expect(try Self.isYours(rows, in: app) == mine, "\(rows.map(\.told))")
            }
        }
    }

    @Test func aLinkAPhotoAndAVoiceMessageOfYoursCountLikeAText() throws {
        #expect(try Self.isYours([M.note("Today, 3:33 PM"), M.link(M.mine("example.com/ab"))], in: .messages))
        #expect(try !Self.isYours([M.note("Today, 3:33 PM"), M.link(M.theirs("example.com/ab"))], in: .messages))
        for newest in [A.photo(), A.voice("5 seconds")] {
            #expect(try Self.isYours([A.day("Mon, Dec. 21"), newest], in: .whatsApp), "\(newest.told)")
            #expect(try Self.isYours([A.theirs("Good morning"), newest], in: .whatsApp), "\(newest.told)")
        }
    }

    @Test(arguments: App.allCases)
    func aChatOfNotesAloneIsNobodys(app: App) throws {
        for rows in [Written.opening(app), Written.below(app, mine: true), Written.opening(app) + Written.below(app, mine: true)] {
            #expect(try !Self.isYours(rows, in: app), "\(rows.map(\.told))")
        }
    }

    @Test(arguments: CatalystChatOtherAppsAcceptanceTests.others)
    func aWindowThatOnlyLooksLikeTheirsTellsNothing(app: String?) throws {
        for own in App.allCases {
            let window = own.window(Written.opening(own) + Written.written(own, 3, mine: true))
            #expect(try !window.element.newestIsYours(in: app), "\(own)")
        }
    }

    @Test(arguments: ["AXTable", "AXList", "AXOutline"], App.allCases)
    func anotherListInTheseAppsTellsNothing(role: String, app: App) throws {
        let pane = app == .messages ? M(rows: []).pane : A(rows: []).pane
        let texts = Written.texts.enumerated().map { (text: $1, frame: CGRect(x: pane.maxX - 136, y: 100 + CGFloat($0) * 40, width: 120, height: 35)) }
        let list = ChatElement.list(role, pane, texts)
        let element = app == .messages ? M(rows: [], realList: list).element : A(rows: [], realList: list).element
        #expect(try !element.newestIsYours(in: app == .messages ? M.app : A.app))
    }

    @Test(arguments: App.allCases)
    func whateverIsNotToldTheirMessagesAreNeverTakenForYours(app: App) throws {
        let window = app.window(Written.opening(app) + Written.written(app, 3, mine: false) + Written.below(app, mine: false))
        let tree = window.element.tree, field = try #require(tree.focused), id = app == .messages ? M.app : A.app
        let isYours = { (tree: FailingTree) in ChatReads.newestIsYours(tree, above: field, in: id) }
        let wrong = CatalystChatCutShortAcceptanceTests.faults(tree) { _ = isYours($0) }.filter { isYours(FailingTree(base: tree, fault: $0)) }
        #expect(wrong.isEmpty, "\(wrong.count) reads, such as \(wrong.prefix(5))")
    }
}
