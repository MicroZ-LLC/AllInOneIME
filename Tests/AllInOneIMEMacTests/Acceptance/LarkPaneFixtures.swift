import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import CoreGraphics
import Foundation
import Testing

enum LarkGeometry {
    static let box = CGRect(x: 300, y: 500, width: 500, height: 40)
    static let header = CGRect(x: 300, y: 0, width: 500, height: 40)
    static let messages = CGRect(x: 300, y: 40, width: 500, height: 460)
    static let leftRail = CGRect(x: 20, y: 0, width: 200, height: 500)
    static let rightRail = CGRect(x: 850, y: 0, width: 100, height: 500)
    static let belowBox = CGRect(x: 300, y: 560, width: 500, height: 100)
}

enum LarkChatListShape: String, CaseIterable, CustomTestStringConvertible {
    case list, wrappedGroups, flatGroups
    var testDescription: String { rawValue }
}

extension LarkConversation {
    static let chatLastLines = ["Last: Gus sent the file", "Last: Hana says see you Monday"]
    static let chatListTexts = otherChats + chatLastLines

    static func chatItems(at depth: Int, frame: CGRect? = nil) -> [LarkNode] {
        var nodes: [LarkNode] = []
        for (name, last) in zip(otherChats, chatLastLines) {
            nodes.append(LarkNode(depth: depth, role: kAXGroupRole as String, frame: frame))
            nodes.append(LarkNode(depth: depth + 1, role: kAXStaticTextRole as String, value: name, frame: frame))
            nodes.append(LarkNode(depth: depth + 1, role: kAXStaticTextRole as String, value: last, frame: frame))
        }
        return nodes
    }

    static func chatList(_ shape: LarkChatListShape, at depth: Int, frame: CGRect? = nil) -> [LarkNode] {
        switch shape {
        case .list: return [LarkNode(depth: depth, role: kAXListRole as String, frame: frame)] + chatItems(at: depth + 1, frame: frame)
        case .wrappedGroups: return [LarkNode(depth: depth, role: kAXGroupRole as String, frame: frame)] + chatItems(at: depth + 1, frame: frame)
        case .flatGroups: return chatItems(at: depth, frame: frame)
        }
    }

    static func listOf(_ texts: [String], role: String, at depth: Int, frame: CGRect? = nil) -> [LarkNode] {
        var nodes = [LarkNode(depth: depth, role: role, frame: frame)]
        for text in texts {
            nodes.append(LarkNode(depth: depth + 1, role: kAXGroupRole as String, frame: frame))
            nodes.append(LarkNode(depth: depth + 2, role: kAXStaticTextRole as String, value: text, frame: frame))
        }
        return nodes
    }

    static func group(at depth: Int, frame: CGRect? = nil) -> LarkNode {
        LarkNode(depth: depth, role: kAXGroupRole as String, frame: frame)
    }

    static func text(_ value: String, at depth: Int, frame: CGRect? = nil) -> LarkNode {
        LarkNode(depth: depth, role: kAXStaticTextRole as String, value: value, frame: frame)
    }

    static func navigation(at depth: Int) -> [LarkNode] { panes(navigation: true, main: false, at: depth) }

    static func longMessages(characters: Int) -> [String] {
        (1...5).map { "Long \($0): " + String(repeating: "x", count: characters / 3) }
    }
}

enum LarkPane {
    static let characters = LarkConversationWalkAcceptanceTests.characters

    static func read<Tree: AccessibilityTree>(_ tree: Tree, focused: Tree.Element, characters: Int = LarkPane.characters,
                                              elements: Int = 6000) -> (lines: [String], source: FrontContext.Source?) {
        var walk = ConversationWalk(tree: tree, characters: characters, elements: elements)
        let source = walk.source(above: focused)
        guard case let .conversation(_, messages, _)? = source else { return ([], source) }
        let lines = messages.flatMap { $0.split(separator: "\n").map(String.init) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return (lines, source)
    }

    static func read(_ body: [LarkNode], characters: Int = LarkPane.characters, elements: Int = 6000)
        -> (lines: [String], source: FrontContext.Source?) {
        let tree = LarkTree(LarkConversation.window(around: body))
        return read(tree, focused: tree.focused, characters: characters, elements: elements)
    }

    static func taken(_ lines: [String], from texts: [String]) -> [String] {
        texts.filter { text in lines.contains { $0.contains(text) } }
    }
}

final class LarkCalls: @unchecked Sendable {
    var count = 0
    var valueReads: [Int] = []
}

struct LarkWatchedTree: AccessibilityTree {
    let base: LarkTree
    var unansweredChildren: Set<Int> = []
    var unansweredRoles: Set<Int> = []
    var unansweredFocus: Set<Int> = []
    var unansweredValues: Set<Int> = []
    var timeUpAfter: Int?
    let calls = LarkCalls()

    var focused: Int { base.focused }
    var timeUp: Bool { timeUpAfter.map { calls.count >= $0 } ?? false }

    func string(_ element: Int, _ name: String) -> String? {
        calls.count += 1
        if name == kAXValueAttribute { calls.valueReads.append(element) }
        return name == kAXValueAttribute && unansweredValues.contains(element) ? nil : base.string(element, name)
    }

    func answer(_ element: Int, _ name: String) -> AccessibilityAnswer<String?> {
        calls.count += 1
        if name == kAXValueAttribute { calls.valueReads.append(element) }
        if unansweredRoles.contains(element), name == kAXRoleAttribute || name == kAXSubroleAttribute { return .unanswered }
        if unansweredValues.contains(element), name == kAXValueAttribute { return .unanswered }
        return base.answer(element, name)
    }

    func answer(focusOf element: Int) -> AccessibilityAnswer<Bool> {
        calls.count += 1
        if timeUp { return .timeUp }
        return unansweredFocus.contains(element) ? .unanswered : base.answer(focusOf: element)
    }

    func answer(childrenOf element: Int) -> AccessibilityAnswer<[Int]> {
        calls.count += 1
        return unansweredChildren.contains(element) ? .unanswered : base.answer(childrenOf: element)
    }

    func strings(_ element: Int, _ names: [String]) -> [String: String] {
        calls.count += 1
        return base.strings(element, names)
    }

    func parent(of element: Int) -> Int? {
        calls.count += 1
        return base.parent(of: element)
    }

    func children(of element: Int) -> [Int] {
        calls.count += 1
        return base.children(of: element)
    }

    func frame(of element: Int) -> CGRect? {
        calls.count += 1
        return timeUp ? nil : base.frame(of: element)
    }
    func visibleText(of element: Int) -> String? { base.visibleText(of: element) }
    func selectsText(_ element: Int) -> Bool { base.selectsText(element) }
    func same(_ element: Int, _ other: Int) -> Bool { base.same(element, other) }
}
