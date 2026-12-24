import AllInOneIMEMac
import ApplicationServices
import CoreGraphics
import Foundation

struct LarkNode {
    var depth: Int
    var role: String
    var subrole = ""
    var value = ""
    var focused = false
    var focusedLater = false
    var axFocused = false
    var frame: CGRect?
    var tag = ""
}

enum LarkConversation {
    static let larkID = "com.larksuite.larkApp"
    static let sidebarTexts = ["Sidebar: Dana Example", "Sidebar: Eli Example"]
    static let otherWebAreaText = "Other web area: Fay Example"
    static let earlier = ["Earlier: the plan from yesterday", "Earlier still: the agenda of the week"]
    static let messages = ["Lunch at noon?", "Sounds good, which place?", "The noodle shop on Elm Street.", "See you there at 12:15."]
    static let transcript = earlier + messages
    static let presentEmpty = "\u{1}"
    static let header = "Header: Dana Example"
    static let hint = "Hint: press Enter to send"
    static let draft = "Draft: remind me about the invoice"
    static let secret = "not-a-real-password-42"
    static let otherChats = ["Chat: Gus Example", "Chat: Hana Example"]
    static let outside = sidebarTexts + [otherWebAreaText, header, hint, draft, secret]

    static func window(_ parts: LarkParts = LarkParts()) -> [LarkNode] { window(around: page(at: 11, parts)) }

    static func window(around body: [LarkNode]) -> [LarkNode] {
        var nodes = [LarkNode(depth: 0, role: kAXWindowRole as String)]
        nodes.append(LarkNode(depth: 1, role: kAXGroupRole as String))
        for text in sidebarTexts { nodes.append(LarkNode(depth: 2, role: kAXStaticTextRole as String, value: text, frame: LarkReal.sidebarText)) }
        for level in 1...8 { nodes.append(LarkNode(depth: level, role: kAXGroupRole as String)) }
        nodes.append(LarkNode(depth: 9, role: kAXScrollAreaRole as String))
        nodes.append(LarkNode(depth: 10, role: "AXWebArea", frame: LarkReal.web))
        nodes += body
        nodes.append(LarkNode(depth: 4, role: kAXGroupRole as String))
        nodes.append(LarkNode(depth: 5, role: "AXWebArea", frame: LarkReal.otherWeb))
        nodes.append(LarkNode(depth: 6, role: kAXStaticTextRole as String, value: otherWebAreaText, frame: LarkReal.otherWebText))
        return nodes
    }

    static func group(at depth: Int, subrole: String = "", frame: CGRect? = nil) -> LarkNode {
        LarkNode(depth: depth, role: kAXGroupRole as String, subrole: subrole, frame: frame)
    }

    static func text(_ value: String, at depth: Int, subrole: String = "", frame: CGRect? = nil) -> LarkNode {
        LarkNode(depth: depth, role: kAXStaticTextRole as String, subrole: subrole, value: value, frame: frame)
    }

    static func shifted(_ nodes: [LarkNode], by depth: Int) -> [LarkNode] {
        nodes.map {
            var node = $0
            node.depth += depth
            return node
        }
    }

    static func webViewHost() -> [LarkNode] {
        var nodes = [LarkNode(depth: 0, role: kAXWindowRole as String), LarkNode(depth: 1, role: kAXGroupRole as String)]
        nodes.append(LarkNode(depth: 2, role: "AXWebArea", focused: true))
        nodes.append(LarkNode(depth: 3, role: kAXGroupRole as String, subrole: "AXLandmarkNavigation"))
        for chat in otherChats { nodes.append(LarkNode(depth: 4, role: kAXStaticTextRole as String, value: chat)) }
        nodes.append(LarkNode(depth: 3, role: kAXGroupRole as String, subrole: "AXLandmarkMain"))
        for message in messages {
            nodes.append(LarkNode(depth: 4, role: kAXGroupRole as String))
            nodes.append(LarkNode(depth: 5, role: kAXStaticTextRole as String, value: message))
        }
        nodes.append(LarkNode(depth: 4, role: kAXGroupRole as String))
        nodes.append(LarkNode(depth: 5, role: kAXTextAreaRole as String, focusedLater: true))
        return nodes
    }

    static func electronChat() -> [LarkNode] {
        var nodes = [LarkNode(depth: 0, role: kAXWindowRole as String), LarkNode(depth: 1, role: kAXGroupRole as String)]
        nodes.append(LarkNode(depth: 2, role: "AXWebArea", focused: true))
        for text in otherChats + messages {
            nodes.append(LarkNode(depth: 3, role: kAXGroupRole as String))
            nodes.append(LarkNode(depth: 4, role: kAXStaticTextRole as String, value: text))
        }
        return nodes
    }

    static func encoded(_ frame: CGRect?) -> String {
        frame.map { [$0.minX, $0.minY, $0.width, $0.height].map { String(Double($0)) }.joined(separator: ",") } ?? ""
    }

    static func flags(_ node: LarkNode) -> String {
        (node.focused ? "F" : "") + (node.focusedLater ? "G" : "") + (node.axFocused ? "A" : "")
    }

    static func encoded(_ nodes: [LarkNode]) -> String {
        let lines = nodes.map {
            [String($0.depth), $0.role, $0.subrole, $0.value, flags($0), encoded($0.frame)].joined(separator: "\t")
        }
        return Data(lines.joined(separator: "\n").utf8).base64EncodedString()
    }
}

struct LarkTree: AccessibilityTree {
    private(set) var nodes: [LarkNode]
    private(set) var parents: [Int?] = []
    private(set) var kids: [[Int]] = []
    let focused: Int

    init(_ nodes: [LarkNode] = LarkConversation.window()) {
        self.nodes = nodes
        focused = nodes.firstIndex { $0.focused } ?? 0
        kids = Array(repeating: [], count: nodes.count)
        var stack: [Int] = []
        for (index, node) in nodes.enumerated() {
            while let last = stack.last, nodes[last].depth >= node.depth { stack.removeLast() }
            parents.append(stack.last)
            if let parent = stack.last { kids[parent].append(index) }
            stack.append(index)
        }
    }

    var timeUp: Bool { false }

    func index(of value: String) -> Int? { nodes.firstIndex { $0.value == value } }

    func ancestors(of element: Int) -> [Int] {
        var found: [Int] = []
        var current = element
        while let parent = parents[current] {
            found.append(parent)
            current = parent
        }
        return found
    }

    func string(_ element: Int, _ name: String) -> String? {
        let node = nodes[element]
        let text: String
        switch name {
        case kAXRoleAttribute: text = node.role
        case kAXSubroleAttribute: text = node.subrole
        case kAXValueAttribute: text = node.value == LarkConversation.presentEmpty ? "" : node.value
        default: text = ""
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func answer(_ element: Int, _ name: String) -> AccessibilityAnswer<String?> {
        let value = nodes[element].value
        if name == kAXValueAttribute, !value.isEmpty, value != LarkConversation.presentEmpty, string(element, name) == nil { return .told("") }
        return .told(string(element, name))
    }
    func answer(childrenOf element: Int) -> AccessibilityAnswer<[Int]> { .told(kids[element]) }
    func strings(_ element: Int, _ names: [String]) -> [String: String] {
        names.reduce(into: [:]) { $0[$1] = string(element, $1) }
    }
    func parent(of element: Int) -> Int? { parents[element] }
    func children(of element: Int) -> [Int] { kids[element] }
    func frame(of element: Int) -> CGRect? { nodes[element].frame }
    func visibleText(of element: Int) -> String? { nil }
    func selectsText(_ element: Int) -> Bool { nodes[element].role == kAXTextAreaRole as String }
    func answer(focusOf element: Int) -> AccessibilityAnswer<Bool> { .told(nodes[element].axFocused) }
    func same(_ element: Int, _ other: Int) -> Bool { element == other }
}
