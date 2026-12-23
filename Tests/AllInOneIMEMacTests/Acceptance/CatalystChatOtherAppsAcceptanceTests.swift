import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

struct CatalystChatOtherAppsAcceptanceTests {
    typealias M = MessagesWindow
    typealias A = WhatsAppWindow

    static let others: [String?] = [
        nil, "com.example.chat", "ru.keepcoder.Telegram", "com.tinyspeck.slackmacgap", "desktop.WhatsApp", "com.apple.MobileSMS.notes",
        "net.whatsapp.WhatsApp.helper", "com.apple.Notes",
    ]

    static let messages = M(rows: [
        M.note("Monday, 9:41 AM"), M.theirs("Good morning"), M.mine("Good morning to you"), M.note("Today, 3:33 PM"),
        M.link(M.mine("example.com/ab")), M.theirs("Thank you"), M.receipt("Read 3:33 PM"), M.note("Anna Brown has notifications silenced"),
    ])

    static let whatsApp = A(rows: [A.theirs("Yes"), A.mine("It is"), A.day("Mon, Dec. 21"), A.theirs("Good")])

    func expect(_ element: ChatElement, in app: String?, isReadAs source: FrontContext.Source, typing: String, name: String,
                sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(try element.reply(in: app) == source, sourceLocation: sourceLocation)
        let read = try element.typing(in: app)
        #expect(read.name == name, sourceLocation: sourceLocation)
        #expect(read.messages == typing, sourceLocation: sourceLocation)
    }

    @Test(arguments: others)
    func m6_aWindowLikeTheOneOfMessagesInAnotherAppIsReadAsBefore(app: String?) throws {
        let labels = [
            "Monday, 9:41 AM", "Today, 3:33 PM", "Your iMessage, example.com/ab, 3:33 PM", "Read 3:33 PM", "Anna Brown has notifications silenced",
        ]
        try expect(Self.messages.element, in: app, isReadAs: .conversation(name: "Anna Brown, Ben Carter E.", messages: labels, rows: false),
                   typing: labels.joined(separator: "\n"), name: "Anna Brown, Ben Carter E.")
    }

    @Test(arguments: others)
    func m6_aWindowLikeTheOneOfWhatsAppInAnotherAppIsReadAsBefore(app: String?) throws {
        let told = [
            "message, Yes, 3:33 PM, Received from Anna Brown", "Your message, It is, 3:33 PM, Sent to Anna Brown", "Mon, Dec. 21",
            "message, Good, 3:33 PM, Received from Anna Brown",
        ]
        try expect(Self.whatsApp.element, in: app, isReadAs: .conversation(name: "Anna Brown", messages: told, rows: false),
                   typing: told.joined(separator: "\n"), name: "Anna Brown")
    }

    @Test(arguments: others)
    func m6_notesInAWindowLikeTheOneOfWhatsAppInAnotherAppAreReadAsBefore(app: String?) throws {
        let rows = [WhatsAppNotesAcceptanceTests.encrypted, A.theirs("Yes"), A.mine("It is"), WhatsAppNotesAcceptanceTests.left]
        try expect(A(rows: rows).element, in: app, isReadAs: .conversation(name: "Anna Brown", messages: rows.map(\.told), rows: false),
                   typing: rows.map(\.told).joined(separator: "\n"), name: "Anna Brown")
    }

    static let words = ["Good morning", "Good morning to you", "Today, 3:33 PM", "Thank you", "Delivered"]

    static func texts(_ spans: [(x: CGFloat, width: CGFloat)]) -> [(text: String, frame: CGRect)] {
        zip(words, spans).enumerated().map { ($1.0, CGRect(x: $1.1.x, y: 100 + CGFloat($0) * 40, width: $1.1.width, height: 35)) }
    }

    @Test(arguments: ["AXTable", "AXList", "AXOutline"], ["", "TranscriptCollectionView"])
    func m6_aRealListInMessagesIsReadAsBefore(role: String, id: String) throws {
        let texts = Self.texts([(573, 120), (1117, 120), (573, 664), (573, 120), (1155, 66)])
        var window = Self.messages
        window.realList = .list(role, window.pane, id: id, texts)
        let sides = ["them: Good morning", "me: Good morning to you", "Today, 3:33 PM", "them: Thank you", "me: Delivered"]
        try expect(window.element, in: M.app, isReadAs: .conversation(name: M.name, messages: sides), typing: Self.words.joined(separator: "\n"), name: M.name)
        window.realList = .list(role, window.window, id: id, texts)
        try expect(window.element, in: M.app, isReadAs: .conversation(name: M.name, messages: Self.words),
                   typing: Self.words.joined(separator: "\n"), name: M.name)
    }

    @Test(arguments: ["AXTable", "AXList", "AXOutline"], ["", "ChatMessagesTableView"])
    func m6_aRowInTheMiddleOfARealListInWhatsAppIsReadAsBefore(role: String, id: String) throws {
        var window = Self.whatsApp
        window.realList = .list(role, window.pane, id: id, Self.texts([(622, 120), (1334, 120), (1003, 70), (1003, 70)]))
        try expect(window.element, in: A.app, isReadAs: .conversation(name: A.name, messages: [
            "them: Good morning", "me: Good morning to you", "Today, 3:33 PM", "Thank you",
        ]), typing: Self.words.prefix(4).joined(separator: "\n"), name: A.name)
    }

    @Test(arguments: ["AXTable", "AXList", "AXOutline"], ["", "ChatMessagesTableView"])
    func m6_aRealListInWhatsAppIsReadAsBefore(role: String, id: String) throws {
        let texts = Self.texts([(622, 120), (1334, 120), (1003, 70), (622, 120), (1388, 66)])
        var window = Self.whatsApp
        window.realList = .list(role, window.pane, id: id, texts)
        let sides = ["them: Good morning", "me: Good morning to you", "Today, 3:33 PM", "them: Thank you", "me: Delivered"]
        try expect(window.element, in: A.app, isReadAs: .conversation(name: A.name, messages: sides), typing: Self.words.joined(separator: "\n"), name: A.name)
        window.realList = .list(role, window.window, id: id, texts)
        try expect(window.element, in: A.app, isReadAs: .conversation(name: A.name, messages: Self.words),
                   typing: Self.words.joined(separator: "\n"), name: A.name)
    }
}
