import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

enum ChatTrees {
    static let slack = "com.tinyspeck.slackmacgap", discord = "com.hnc.discord", whatsApp = "net.whatsapp.WhatsApp"
    static let messages = "com.apple.MobileSMS", telegram = "ru.keepcoder.Telegram", line = "jp.naver.line.mac"

    struct Built {
        fileprivate var lines: [String] = []
        fileprivate var words: [(node: Int, attribute: String, text: String)] = []

        @discardableResult
        mutating func add(_ depth: Int, _ node: String, title: String? = nil, value: String? = nil) -> Int {
            if let title { words.append((lines.count, kAXTitleAttribute, title)) }
            if let value { words.append((lines.count, kAXValueAttribute, value)) }
            lines.append(String(repeating: "  ", count: depth) + node)
            return lines.count - 1
        }

        var tree: FixtureTree {
            var tree = FixtureTree(lines.joined(separator: "\n"))
            for word in words { tree.set(word.attribute, of: word.node, to: word.text) }
            return tree
        }
    }

    struct Said {
        var id: String?
        var sender: String
        var clock: String
        var text: String
        var line: String { "\(sender) \(clock) \(text)" }

        init(_ id: String?, _ sender: String, _ clock: String, _ text: String) {
            (self.id, self.sender, self.clock, self.text) = (id, sender, clock, text)
        }
    }

    static func slackID(_ number: Int, _ list: String = "message-list") -> String { "\(list)_\(1_700_000_100 + number).000100" }
    static func discordID(_ number: Int) -> String { "chat-messages-1000-\(2000 + number)" }

    static func row(_ said: Said, _ depth: Int, y: Int, x: Int = 200, width: Int = 600, to built: inout Built) {
        built.add(depth, "AXGroup\(said.id.map { " id=\($0)" } ?? "") (\(x),\(y),\(width),40)")
        built.add(depth + 1, "AXGroup/AXDocument (\(x),\(y),\(width),40)")
        built.add(depth + 2, "AXButton (\(x),\(y),90,20)", title: said.sender)
        built.add(depth + 2, "AXLink (\(x + 90),\(y),60,20)")
        built.add(depth + 3, "AXStaticText (\(x + 90),\(y),60,20)", value: said.clock)
        built.add(depth + 2, "AXGroup (\(x),\(y + 20),\(width),20)")
        built.add(depth + 3, "AXStaticText (\(x),\(y + 20),\(width),20)", value: said.text)
    }

    static func page(_ built: inout Built) {
        built.add(0, "AXWindow/AXStandardWindow (0,0,800,800)", title: "Example window")
        built.add(1, "AXWebArea (0,0,800,800)", title: "Example page")
    }

    static func sidebar(_ built: inout Built, depth: Int = 2) {
        built.add(depth, "AXGroup/AXLandmarkNavigation (0,0,200,800)")
        built.add(depth + 1, "AXList (0,0,200,800)")
        for (index, name) in ["Elsewhere one", "Elsewhere two"].enumerated() {
            built.add(depth + 2, "AXGroup id=\(slackID(900 + index)) (0,\(index * 60),200,60)")
            built.add(depth + 3, "AXStaticText (10,\(index * 60),180,20)", value: name)
            built.add(depth + 3, "AXStaticText (10,\(index * 60 + 20),180,20)", value: "Elsewhere last words \(index)")
        }
    }

    static func field(_ built: inout Built, _ depth: Int, y: Int = 710, x: Int = 200, width: Int = 600, role: String = "AXTextArea",
                      focused: Bool = true) {
        built.add(depth, "\(role) (\(x),\(y),\(width),40)\(focused ? " <== FOCUSED" : "")", value: "Draft words")
    }

    static func channel(_ messages: [Said], typing: String? = nil) -> FixtureTree {
        var built = Built()
        page(&built)
        sidebar(&built)
        built.add(2, "AXGroup/AXApplicationDialog (200,0,600,800)")
        built.add(3, "AXList/AXContentList (200,755,1,2)")
        for (index, message) in messages.enumerated() { row(message, 4, y: 60 + index * 40, to: &built) }
        if let typing {
            built.add(3, "AXGroup (200,680,600,20)")
            built.add(4, "AXStaticText (200,680,600,20)", value: typing)
        }
        built.add(3, "AXGroup (200,700,600,60)")
        field(&built, 4)
        return built.tree
    }

    struct Bubble {
        var mine: Bool
        var text: String
    }

    static func bubbles(_ said: [Bubble], role: String = "AXTable") -> FixtureTree {
        var built = Built()
        built.add(0, "AXWindow/AXStandardWindow (0,0,800,800)", title: "Example window")
        built.add(1, "AXSplitGroup (0,0,800,800)")
        built.add(2, "AXScrollArea (0,0,199,800)")
        built.add(3, "AXTable (0,0,199,800)")
        nativeRow("Elsewhere native words", x: 0, y: 0, width: 199, depth: 4, to: &built)
        built.add(2, "AXSplitter (199,0,1,800)")
        built.add(2, "AXGroup (200,0,600,800)")
        built.add(3, "AXGroup (200,0,600,40)")
        built.add(4, "AXStaticText (210,10,200,20)", value: "Example person")
        built.set(identifier: "NavigationBar_HeaderViewButton")
        built.add(3, "AXScrollArea (200,40,600,640)")
        built.add(4, "\(role) (200,40,600,640)")
        for (index, bubble) in said.enumerated() {
            let y = 60 + index * 40
            built.add(5, "AXRow (200,\(y),600,40)")
            built.add(6, "AXCell (200,\(y),600,40)")
            built.add(7, "AXStaticText (\(bubble.mine ? 460 : 210),\(y),330,30)", value: bubble.text)
        }
        field(&built, 3)
        return built.tree
    }

    static func nativeRow(_ text: String, x: Int, y: Int, width: Int, depth: Int, to built: inout Built) {
        built.add(depth, "AXRow (\(x),\(y),\(width),40)")
        built.add(depth + 1, "AXCell (\(x),\(y),\(width),40)")
        built.add(depth + 2, "AXStaticText (\(x + 5),\(y),\(width - 10),20)", value: text)
    }

    static let threeSaid = [
        Said(slackID(1), "Ann Example", "10:02 AM", "First example words"),
        Said(slackID(2), "Bob Sample", "10:03 AM", "Second example words"),
        Said(slackID(3), "Ann Example", "10:05 AM", "Third example words"),
    ]

    static func read<Tree: AccessibilityTree>(_ tree: Tree, app: String, focused: Tree.Element) -> [ChatTranscript.Message] {
        RecentMessages.read(tree, app: app, focused: { focused }, refused: { false })
    }

    static func read(_ tree: FixtureTree, app: String = slack) throws -> [ChatTranscript.Message] {
        read(tree, app: app, focused: try #require(tree.focused, "premise: no field with the caret"))
    }

    static func texts(_ tree: FixtureTree, app: String = slack) throws -> [String] { try read(tree, app: app).map(\.text) }

    static func reply(_ tree: FixtureTree, app: String = slack) throws -> [String]? {
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        walk.tellsSides = ConversationRows.isBubbleChat(app)
        guard case let .conversation(_, lines, _) = walk.source(above: try #require(tree.focused)) else { return nil }
        return lines
    }

    static func isSuffix<Value: Equatable>(_ part: [Value], of whole: [Value]) -> Bool {
        part.count <= whole.count && Array(whole.suffix(part.count)) == part
    }

    struct Recorded: CustomTestStringConvertible, Sendable {
        var name: String
        var app: String
        var isNative = false
        var tree: @Sendable () throws -> FixtureTree
        var testDescription: String { name }
    }

    static let recorded: [Recorded] = [
        Recorded(name: "Slack's recorded window", app: slack) { try FrontContextFixtureTests.slack().tree },
        Recorded(name: "a Slack channel with a typing line", app: slack) { channel(threeSaid, typing: "Bob Sample is typing") },
        Recorded(name: "Discord", app: discord) {
            channel(threeSaid.enumerated().map { Said(discordID($0), $1.sender, $1.clock, $1.text) })
        },
        Recorded(name: "a page whose rows have no ids", app: line) {
            channel(threeSaid.map { Said(nil, $0.sender, $0.clock, $0.text) })
        },
        Recorded(name: "a bubble chat with both sides", app: messages, isNative: true) { bubbles(bothSides) },
        Recorded(name: "a bubble chat with one side", app: telegram, isNative: true) { bubbles(bothSides.filter { !$0.mine }) },
    ]

    static let bothSides = [
        Bubble(mine: false, text: "Their example one"), Bubble(mine: true, text: "My example two"),
        Bubble(mine: false, text: "Their example three"), Bubble(mine: true, text: "My example four"),
        Bubble(mine: false, text: "Their example five"), Bubble(mine: true, text: "My example six"),
    ]
}

extension ChatTrees.Built {
    mutating func set(identifier: String) { words.append((lines.count - 1, kAXIdentifierAttribute, identifier)) }
}

struct SpentTree: AccessibilityTree {
    enum End: CaseIterable, Sendable { case timeIsUp, nothingIsTold }

    final class Calls {
        var made = 0
        var log: [String] = []
    }

    let tree: FixtureTree
    var stopsAt = Int.max
    var end = End.timeIsUp
    var onlyOnce = false
    let calls = Calls()

    private func spent(_ what: String) -> Bool {
        calls.made += 1
        calls.log.append(what)
        return onlyOnce ? calls.made == stopsAt : calls.made >= stopsAt
    }

    var timeUp: Bool { end == .timeIsUp && !onlyOnce && calls.made >= stopsAt }
    func string(_ element: Int, _ name: String) -> String? { spent("\(element) \(name)") ? nil : tree.string(element, name) }
    func answer(_ element: Int, _ name: String) -> AccessibilityAnswer<String?> {
        spent("\(element) \(name)") ? (end == .timeIsUp ? .timeUp : .unanswered) : tree.answer(element, name)
    }
    func answer(childrenOf element: Int) -> AccessibilityAnswer<[Int]> {
        spent("\(element) children") ? (end == .timeIsUp ? .timeUp : .unanswered) : tree.answer(childrenOf: element)
    }
    func strings(_ element: Int, _ names: [String]) -> [String: String] { spent("\(element) strings") ? [:] : tree.strings(element, names) }
    func parent(of element: Int) -> Int? { spent("\(element) parent") ? nil : tree.parent(of: element) }
    func children(of element: Int) -> [Int] { spent("\(element) children") ? [] : tree.children(of: element) }
    func frame(of element: Int) -> CGRect? { spent("\(element) frame") ? nil : tree.frame(of: element) }
    func visibleText(of element: Int) -> String? { spent("\(element) visible") ? nil : tree.visibleText(of: element) }
    func selectsText(_ element: Int) -> Bool { spent("\(element) selects") ? false : tree.selectsText(element) }
    func same(_ element: Int, _ other: Int) -> Bool { tree.same(element, other) }
}
