import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

struct CatalystChatCutShortAcceptanceTests {
    typealias M = MessagesWindow
    typealias A = WhatsAppWindow

    struct Scene: Sendable, CustomTestStringConvertible {
        var testDescription: String
        var app: String
        var element: ChatElement
        var rows: [ChatRow]

        init<Window: ChatWindow>(_ name: String, _ window: Window) {
            (testDescription, app, element, rows) = (name, Window.app, window.element, window.rows)
        }

        var typed: Set<String> {
            let texts = rows.filter { $0.side != nil || app == A.app }.map { app == A.app ? $0.typedInWhatsApp : $0.words }
            return Set(texts.flatMap { $0.split(whereSeparator: \.isWhitespace).map(String.init) })
        }
    }

    static func narrow(sidebar: CGFloat) -> MessagesWindow {
        M(window: CGRect(x: 233, y: 78, width: 340 + sidebar, height: 768), sidebar: sidebar, rows: [
            M.note("Monday, 9:41 AM"), M.theirs("A long one of theirs").wide(230), M.mine("A short one of mine").wide(50),
            M.theirs("Short").wide(50), M.note("Today, 3:33 PM"), M.link(M.mine("example.com/ab")).wide(200), M.receipt("Delivered"),
            M.theirs("Another long one from there").wide(230), M.note("Anna Brown has notifications silenced"),
        ])
    }

    static let scenes = [
        Scene("Messages as measured", MessagesConversationAcceptanceTests.measured),
        Scene("Messages in a narrow window with the sidebar", narrow(sidebar: 320)),
        Scene("Messages in a narrow window without the sidebar", narrow(sidebar: 0)),
        Scene("WhatsApp", A(rows: [
            A.theirs("Are you at home").wide(210), A.mine("Not yet").wide(120), A.day("Mon, Dec. 21"), A.mine("A long one of mine").wide(562),
            A.theirs("Is the room free").wide(530),
        ])),
        Scene("WhatsApp with notes", A(rows: [
            A.note("Messages and calls are end-to-end encrypted"), A.theirs("Are you at home").wide(210), A.mine("Not yet").wide(120),
            A.note("Ben created this group").wide(190), A.theirs("Is the room free").wide(530), A.mine("It is").wide(84),
            A.day("Tue, Dec. 22"), A.note("Ben left", as: "AXStaticText").wide(80),
        ])),
    ]

    static func faults(_ tree: FixtureTree, _ read: (FailingTree) -> Void) -> [FailingTree.Fault] {
        let whole = FailingTree(base: tree)
        read(whole)
        let calls = whole.log.calls
        return calls.indices.flatMap { [.noAnswer($0 + 1), .timeEndsBefore($0 + 1), .timeEndsDuring($0 + 1)] } + Set(calls).map { .neverAnswers($0) }
    }

    static func problem(_ messages: [String], of rows: [ChatRow]) -> String? {
        var rest = rows[...]
        for message in messages {
            let side = ["me", "them"].first { message.hasPrefix($0 + ": ") }
            let text = side.map { String(message.dropFirst($0.count + 2)) } ?? message
            guard let place = rest.firstIndex(where: { $0.told == text || $0.words == text }) else {
                return "no whole message of the chat, or out of its place: \(message)"
            }
            if let side, side != rest[place].side { return "under the wrong side: \(message)" }
            rest = rest[(place + 1)...]
        }
        return nil
    }

    @Test(arguments: scenes)
    func m7_whateverIsNotToldNoMessageIsCutOrUnderTheWrongSide(scene: Scene) throws {
        let tree = scene.element.tree, field = try #require(tree.focused)
        let read = { (tree: FailingTree) in ChatRead(ChatReads.reply(tree, above: field, in: scene.app))?.messages ?? [] }
        let whole = read(FailingTree(base: tree))
        #expect(whole.count > 3, "premise: the chat is read: \(whole)")
        let wrong = Self.faults(tree) { _ = read($0) }.compactMap { fault in
            Self.problem(read(FailingTree(base: tree, fault: fault)), of: scene.rows).map { "\(fault): \($0)" }
        }
        #expect(wrong.isEmpty, "\(wrong.count) reads, such as\n\(wrong.prefix(12).joined(separator: "\n"))")
    }

    @Test(arguments: scenes)
    func m7_aReadWhoseTimeEndsGivesTheNewestMessagesReadUntilThen(scene: Scene) throws {
        let tree = scene.element.tree, field = try #require(tree.focused)
        let read = { (tree: FailingTree) in ChatRead(ChatReads.reply(tree, above: field, in: scene.app))?.messages ?? [] }
        let plain = { (messages: [String]) in messages.map { $0.replacing(#/^(me|them): /#, with: "") } }
        let log = FailingTree(base: tree), whole = plain(read(log))
        let cut = log.log.calls.indices.map { plain(read(FailingTree(base: tree, fault: .timeEndsBefore($0 + 1)))) }
        for messages in cut { #expect(messages == whole.suffix(messages.count)) }
        #expect(cut.contains { !$0.isEmpty && $0.count < whole.count }, "no read cut short gives anything: \(cut.map(\.count))")
    }

    @Test(arguments: scenes)
    func m7_whateverIsNotToldTheTypingLanguageGetsOnlyWordsOfTheChat(scene: Scene) throws {
        let tree = scene.element.tree, field = try #require(tree.focused)
        let read = { (tree: FailingTree) in ChatReads.typing(tree, above: field, in: scene.app).messages ?? "" }
        let wrong = Self.faults(tree) { _ = read($0) }.compactMap { fault -> String? in
            let text = read(FailingTree(base: tree, fault: fault))
            let words = text.split(whereSeparator: \.isWhitespace).dropFirst(text.count < AutoLanguage.scanned ? 0 : 1)
            let strays = words.filter { !scene.typed.contains(String($0)) }
            return strays.isEmpty ? nil : "\(fault): \(strays)"
        }
        #expect(wrong.isEmpty, "\(wrong.count) reads, such as\n\(wrong.prefix(12).joined(separator: "\n"))")
    }
}
