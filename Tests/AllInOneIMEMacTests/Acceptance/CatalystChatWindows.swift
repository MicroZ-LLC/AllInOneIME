import CoreGraphics
import Foundation

struct ChatElement: Sendable {
    struct Node: Codable, Sendable {
        var depth: Int
        var role: String
        var subrole: String
        var strings: [String: String]
        var frame: CGRect
        var focused: Bool

        var line: String {
            String(repeating: "  ", count: depth) + role + (subrole.isEmpty ? "" : "/" + subrole)
                + " (\(frame.minX),\(frame.minY),\(frame.width),\(frame.height))" + (focused ? " <== FOCUSED" : "")
        }
    }

    var role = "AXGroup"
    var subrole = ""
    var id = ""
    var value = ""
    var description = ""
    var frame: CGRect
    var focused = false
    var children: [ChatElement] = []

    static func text(_ description: String, _ frame: CGRect) -> ChatElement {
        ChatElement(role: "AXStaticText", description: description, frame: frame)
    }

    static func button(_ description: String, _ frame: CGRect, id: String = "", value: String = "") -> ChatElement {
        ChatElement(role: "AXButton", id: id, value: value, description: description, frame: frame)
    }

    static func list(_ role: String, _ frame: CGRect, id: String = "", _ texts: [(text: String, frame: CGRect)]) -> ChatElement {
        let rows = texts.map { text, place in
            let line = CGRect(x: frame.minX, y: place.minY, width: frame.width, height: place.height)
            let words = ChatElement(role: "AXStaticText", value: text, frame: place)
            return role == "AXList" ? ChatElement(frame: line, children: [words])
                : ChatElement(role: "AXRow", frame: line, children: [ChatElement(role: "AXCell", frame: line, children: [words])])
        }
        return ChatElement(role: role, id: id, frame: frame, children: rows)
    }

    var nodes: [Node] { nodes(at: 0) }

    private func nodes(at depth: Int) -> [Node] {
        let strings = ["AXIdentifier": id, "AXValue": value, "AXDescription": description].filter { !$0.value.isEmpty }
        return [Node(depth: depth, role: role, subrole: subrole, strings: strings, frame: frame, focused: focused)]
            + children.flatMap { $0.nodes(at: depth + 1) }
    }

    var tree: FixtureTree {
        let nodes = nodes
        var tree = FixtureTree(nodes.map(\.line).joined(separator: "\n"))
        for (index, node) in nodes.enumerated() {
            for (name, text) in node.strings { tree.set(name, of: index, to: text) }
        }
        return tree
    }
}

struct ChatRow: Sendable {
    enum Kind: Sendable { case message, link, note, receipt }

    var kind = Kind.message
    var words: String
    var told: String
    var side: String?
    var width: CGFloat = 120
    var role = ""
    var shift: CGFloat = 0

    func wide(_ width: CGFloat) -> ChatRow {
        var row = self
        row.width = width
        return row
    }

    func moved(_ shift: CGFloat) -> ChatRow {
        var row = self
        row.shift = shift
        return row
    }

    var unmarked: ChatRow {
        var row = self
        row.told = told.replacingOccurrences(of: WhatsAppWindow.mark, with: "")
        return row
    }

    var typedInWhatsApp: String {
        guard told.contains(WhatsAppWindow.mark) else { return told }
        return words + (told.contains(WhatsAppWindow.date) ? "\n" + WhatsAppWindow.date : "")
    }
}

extension [ChatRow] {
    var lines: [String] {
        let bothSides = Set(compactMap(\.side)).count == 2
        return map { row in (bothSides ? row.side.map { $0 + ": " } ?? "" : "") + row.told }
    }

    var upToTheNewestMessage: [ChatRow] { Array(prefix(through: lastIndex { $0.side != nil } ?? -1)) }

    var words: [String] { filter { $0.kind == .message }.flatMap { $0.words.split(whereSeparator: \.isWhitespace).map(String.init) } }
}

protocol ChatWindow: Sendable {
    static var app: String { get }
    static var name: String { get }
    var rows: [ChatRow] { get }
    var element: ChatElement { get }
}

struct MessagesWindow: ChatWindow {
    static let app = "com.apple.MobileSMS", name = "Anna Brown, Ben Carter E."
    static let sidebarTexts = [
        "Ben Carter,1", "Ivo Jones, " + String(repeating: "a word ", count: 31) + ", Sunday", "Carla Diaz, Lunch on Friday, 1:02 PM",
        "Dora Evans, Shall we go there, 12:40 PM", "Emil Fox, The keys are here, 11:15 AM", "Fay Green, Good morning, 9:01 AM",
        "Gus Hall, It rains, Yesterday", "Hana Ito, Which train is it, Yesterday",
    ]

    var window = CGRect(x: 233, y: 78, width: 1024, height: 768)
    var sidebar: CGFloat = 320
    var rows: [ChatRow]
    var beside: [ChatElement] = [], above: [ChatElement] = []
    var realList: ChatElement?

    static func theirs(_ words: String, from name: String = "Anna Brown", at time: String = "3:33 PM") -> ChatRow {
        ChatRow(words: words, told: "\(name), \(words), \(time)", side: "them")
    }

    static func mine(_ words: String, from name: String = "Your iMessage", at time: String = "3:33 PM") -> ChatRow {
        ChatRow(words: words, told: "\(name), \(words), \(time)", side: "me")
    }

    static func link(_ message: ChatRow) -> ChatRow {
        ChatRow(kind: .link, words: message.words, told: message.told, side: message.side, width: 300)
    }

    static func note(_ text: String) -> ChatRow { ChatRow(kind: .note, words: text, told: text) }

    static func receipt(_ text: String) -> ChatRow { ChatRow(kind: .receipt, words: text, told: text) }

    var pane: CGRect {
        CGRect(x: window.minX + sidebar, y: window.minY, width: window.width - sidebar, height: window.height)
    }

    func bubble(_ row: ChatRow, at y: CGFloat) -> CGRect {
        CGRect(x: row.side == "me" ? pane.maxX - 20 - row.width : pane.minX + 20, y: y, width: row.width, height: 35)
    }

    private func element(_ row: ChatRow, at y: CGFloat) -> ChatElement {
        let line = CGRect(x: window.minX, y: y, width: window.width, height: 30)
        let bubble = bubble(row, at: y)
        switch row.kind {
        case .note:
            return ChatElement(frame: line, children: [.text(row.told, CGRect(x: pane.minX + 20, y: y, width: pane.width - 40, height: 13))])
        case .receipt:
            return ChatElement(frame: line, children: [.text(row.told, CGRect(x: pane.maxX - 102, y: y, width: 66, height: 12))])
        case .link:
            return ChatElement(description: row.told, frame: line, children: [.button(row.told, bubble, id: "Sticker")])
        case .message:
            let balloon = CGRect(x: bubble.minX + 7, y: bubble.minY + 11, width: bubble.width - 14, height: 19)
            let words = ChatElement(role: "AXTextArea", id: "CKBalloonTextView", value: row.words, frame: balloon)
            let sticker = ChatElement(id: "Sticker", description: row.told, frame: bubble, children: [words])
            return ChatElement(description: row.told, frame: line, children: [sticker])
        }
    }

    private var chats: ChatElement {
        let side = CGRect(x: window.minX, y: window.minY, width: sidebar, height: window.height)
        let search = ChatElement(role: "AXTextField", subrole: "AXSearchField", frame: CGRect(x: side.minX + 12, y: 130, width: 280, height: 28))
        let texts = Self.sidebarTexts.enumerated().map { index, text in
            ChatElement.text(text, CGRect(x: side.minX + 8, y: 170 + CGFloat(index) * 70, width: 300, height: 66))
        }
        return ChatElement(frame: side, children: [
            ChatElement(id: "CKConversationListCollectionView", frame: side, children: [search]),
            ChatElement(id: "ConversationList", frame: side, children: texts),
        ])
    }

    private var entry: ChatElement {
        let left = pane.minX, right = pane.maxX
        let field = CGRect(x: left + 58, y: 804, width: pane.width - 145, height: 31)
        return ChatElement(id: "MessageEntryView", frame: CGRect(x: left, y: 804, width: pane.width, height: 42), children: [
            .button("Add", CGRect(x: left + 11, y: 805, width: 30, height: 30)),
            ChatElement(role: "AXTextField", id: "messageBodyField", frame: field, focused: true),
            .button("Record", CGRect(x: right - 80, y: 805, width: 30, height: 30)),
            .button("Emoji", CGRect(x: right - 40, y: 805, width: 30, height: 30)),
        ])
    }

    var element: ChatElement {
        let transcript = ChatElement(id: "TranscriptCollectionView", description: "Messages", frame: window,
                                     children: rows.enumerated().map { element($1, at: 67 + CGFloat($0) * 43) })
        let title = ChatElement.button("Info", CGRect(x: pane.midX - 25, y: 122, width: 51, height: 28), id: "ConversationTitle", value: Self.name)
        let conversation = ChatElement(frame: window, children: [ChatElement(frame: window, children: above + [realList ?? transcript, entry])])
        let content = ChatElement(frame: window, children: (sidebar > 0 ? [chats] : []) + beside + [conversation, title])
        let host = ChatElement(subrole: "iOSContentGroup", frame: window, children: [content])
        return ChatElement(role: "AXWindow", frame: window, children: [host])
    }
}

struct WhatsAppWindow: ChatWindow {
    static let app = "net.whatsapp.WhatsApp", name = "Anna Brown"
    static let chatTexts = ["Ben Carter, Lunch on Friday, 1:02 PM", "Carla Diaz, Shall we go there, 12:40 PM", "Dora Evans, It rains, Yesterday"]

    var window = CGRect(x: 0, y: 34, width: 1470, height: 922)
    var chats: CGFloat = 606
    var headings = "AXHeading"
    var rows: [ChatRow]
    var realList: ChatElement?
    var title = Self.name

    static let mark = "\u{200E}", date = "March 23", earlier = date + ", at 10:36\u{202F}PM", today = "3:33\u{202F}PM"

    static func theirs(_ words: String, from name: String = Self.name, at time: String = earlier) -> ChatRow {
        ChatRow(words: words, told: "\(mark)message, \(words), \(time), \(mark)Received from \(name)", side: "them")
    }

    static func mine(_ words: String, to name: String = Self.name, at time: String = earlier) -> ChatRow {
        ChatRow(words: words, told: "\(mark)Your message, \(words), \(time), \(mark)Sent to \(name), \(mark)Red", side: "me")
    }

    static func photo(to name: String = Self.name, at time: String = earlier) -> ChatRow {
        ChatRow(words: "", told: "\(mark)Your photo, \(time), \(mark)Sent to \(name), \(mark)Red", side: "me", width: 240)
    }

    static func voice(_ length: String, to name: String = Self.name) -> ChatRow {
        ChatRow(words: "", told: "\(mark)Your voice message, \(length), \(mark)Sent to \(name)", side: "me", width: 240, role: "AXButton")
    }

    static func day(_ text: String) -> ChatRow { ChatRow(kind: .note, words: text, told: text, width: 70) }

    static func note(_ text: String, as role: String = "AXButton") -> ChatRow {
        ChatRow(kind: .note, words: text, told: text, width: 542, role: role)
    }

    var pane: CGRect {
        CGRect(x: window.minX + chats, y: window.minY, width: window.width - chats, height: window.height)
    }

    func bubble(_ row: ChatRow, at y: CGFloat) -> CGRect {
        CGRect(x: row.side == "me" ? pane.maxX - 16 - row.width : pane.minX + 16, y: y, width: row.width, height: 36)
    }

    private func element(_ row: ChatRow, at y: CGFloat) -> ChatElement {
        let id = "WAMessageBubbleTableViewCell"
        guard row.side == nil else {
            return ChatElement(role: row.role.isEmpty ? "AXStaticText" : row.role, id: id, description: row.told, frame: bubble(row, at: y))
        }
        let middle = CGRect(x: pane.midX - row.width / 2 + row.shift, y: y + 10, width: row.width, height: 14)
        guard row.role.isEmpty else { return ChatElement(role: row.role, id: id, description: row.told, frame: middle) }
        let date = ChatElement(role: headings, description: row.told, frame: middle)
        return ChatElement(role: "AXHeading", frame: CGRect(x: pane.minX, y: y, width: pane.width, height: 34), children: [date])
    }

    var element: ChatElement {
        let list = ChatElement(id: "ChatMessagesTableView", description: "Messages in chat with Annie", frame: pane,
                               children: rows.enumerated().map { element($1, at: 60 + CGFloat($0) * 40) })
        let composer = CGRect(x: pane.minX + 65, y: 920, width: pane.width - 126, height: 21)
        let content = ChatElement(frame: pane, children: [
            realList ?? list, .button("Attach files", CGRect(x: pane.minX + 10, y: 912, width: 36, height: 36)),
            ChatElement(role: "AXTextArea", id: "ChatBar_ComposerTextView", description: "Write a message.", frame: composer, focused: true),
            .button("Stickers", CGRect(x: pane.maxX - 100, y: 912, width: 36, height: 36)),
            .button("Voice", CGRect(x: pane.maxX - 50, y: 912, width: 36, height: 36)),
        ])
        let header = ChatElement.button(title, CGRect(x: pane.minX + 60, y: 40, width: 200, height: 40), id: "NavigationBar_HeaderViewButton")
        let left = CGRect(x: window.minX, y: window.minY, width: chats - 1, height: window.height)
        let texts = Self.chatTexts.enumerated().map { index, text in
            ChatElement.text(text, CGRect(x: left.minX + 8, y: 150 + CGFloat(index) * 72, width: left.width - 16, height: 70))
        }
        let splitter = CGRect(x: left.maxX - 22, y: window.minY, width: 44, height: window.height)
        let sides = ChatElement(frame: window, children: [
            ChatElement(frame: left, children: [ChatElement(id: "ChatListView_TableView", frame: left, children: texts)]),
            ChatElement(role: "AXSplitter", frame: splitter), ChatElement(frame: pane, children: [content, header]),
        ])
        return ChatElement(role: "AXWindow", frame: window, children: [ChatElement(subrole: "iOSContentGroup", frame: window, children: [sides])])
    }
}
