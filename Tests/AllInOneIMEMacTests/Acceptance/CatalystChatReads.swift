import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

protocol WithoutAKnownList {}

extension WithoutAKnownList {
    var catalystList: Never? {
        get { nil }
        set {}
    }
}

extension Never {
    static func list(in app: String?) -> Never? { nil }
}

protocol WithoutTheNewestSide {}

extension WithoutTheNewestSide {
    var newestIsYours: Bool { false }
}

extension ConversationWalk: WithoutAKnownList, WithoutTheNewestSide {}

enum ChatReads {
    static func reply<Tree: AccessibilityTree>(_ tree: Tree, above field: Tree.Element, in app: String?) -> FrontContext.Source? {
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        walk.tellsSides = app.map(ConversationRows.isBubbleChat) ?? false
        walk.catalystList = .list(in: app)
        return walk.source(above: field)
    }

    static func newestIsYours<Tree: AccessibilityTree>(_ tree: Tree, above field: Tree.Element, in app: String?) -> Bool {
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        walk.tellsSides = app.map(ConversationRows.isBubbleChat) ?? false
        walk.catalystList = .list(in: app)
        return walk.source(above: field) != nil && walk.newestIsYours
    }

    static func typing<Tree: AccessibilityTree>(_ tree: Tree, above field: Tree.Element, in app: String?) -> (name: String?, messages: String?) {
        var walk = ConversationWalk(tree: tree)
        walk.tellsSides = false
        walk.catalystList = .list(in: app)
        let messages = walk.messages(above: field)
        return (walk.name, messages)
    }
}

extension ChatElement {
    func reply(in app: String?) throws -> FrontContext.Source? {
        let tree = tree
        return ChatReads.reply(tree, above: try #require(tree.focused), in: app)
    }

    func newestIsYours(in app: String?) throws -> Bool {
        let tree = tree
        return ChatReads.newestIsYours(tree, above: try #require(tree.focused), in: app)
    }

    func typing(in app: String?) throws -> (name: String?, messages: String?) {
        let tree = tree
        return ChatReads.typing(tree, above: try #require(tree.focused), in: app)
    }
}

struct ChatRead {
    var name: String?
    var messages: [String]
    var rows: Bool
    var latestIsYours: Bool

    init?(_ source: FrontContext.Source?) {
        guard let source, case let .conversation(name, messages, rows) = source else { return nil }
        (self.name, self.messages, self.rows) = (name, messages, rows)
        latestIsYours = FrontContext(app: "Chat", source: source).latestIsYours
    }
}

extension ChatWindow {
    func reply() throws -> ChatRead { try #require(ChatRead(try element.reply(in: Self.app)), "no conversation in \(Self.app): \(rows.lines)") }

    func typingWords() throws -> [String] {
        try #require(try element.typing(in: Self.app).messages, "nothing for the typing language in \(Self.app)")
            .split(whereSeparator: \.isWhitespace).map(String.init)
    }
}

struct FailingTree: AccessibilityTree {
    struct Call: Hashable, Sendable {
        var element: Int
        var name: String
    }

    enum Fault: Sendable {
        case none, noAnswer(Int), timeEndsBefore(Int), timeEndsDuring(Int), neverAnswers(Call)
    }

    final class Log {
        var calls: [Call] = []
    }

    let base: FixtureTree
    var fault = Fault.none
    let log = Log()

    var timeUp: Bool {
        switch fault {
        case let .timeEndsBefore(call): log.calls.count >= call - 1
        case let .timeEndsDuring(call): log.calls.count >= call
        case .none, .noAnswer, .neverAnswers: false
        }
    }

    private func answers(_ element: Int, _ name: String) -> Bool {
        let call = Call(element: element, name: name)
        log.calls.append(call)
        switch fault {
        case .none: return true
        case let .noAnswer(number): return log.calls.count != number
        case let .timeEndsBefore(number), let .timeEndsDuring(number): return log.calls.count < number
        case let .neverAnswers(silent): return call != silent
        }
    }

    private func told<Value>(_ element: Int, _ name: String, _ value: @autoclosure () -> Value) -> AccessibilityAnswer<Value> {
        answers(element, name) ? .told(value()) : timeUp ? .timeUp : .unanswered
    }

    func string(_ element: Int, _ name: String) -> String? { answers(element, name) ? base.string(element, name) : nil }
    func answer(_ element: Int, _ name: String) -> AccessibilityAnswer<String?> { told(element, name, base.string(element, name)) }
    func answer(childrenOf element: Int) -> AccessibilityAnswer<[Int]> { told(element, kAXChildrenAttribute, base.children(of: element)) }
    func strings(_ element: Int, _ names: [String]) -> [String: String] {
        answers(element, names.joined(separator: " ")) ? base.strings(element, names) : [:]
    }
    func parent(of element: Int) -> Int? { answers(element, kAXParentAttribute) ? base.parent(of: element) : nil }
    func children(of element: Int) -> [Int] { answers(element, kAXChildrenAttribute) ? base.children(of: element) : [] }
    func frame(of element: Int) -> CGRect? { answers(element, "AXFrame") ? base.frame(of: element) : nil }
    func visibleText(of element: Int) -> String? { answers(element, "the visible text") ? base.visibleText(of: element) : nil }
    func selectsText(_ element: Int) -> Bool { answers(element, kAXSelectedTextRangeAttribute) && base.selectsText(element) }
    func same(_ element: Int, _ other: Int) -> Bool { element == other }
}
