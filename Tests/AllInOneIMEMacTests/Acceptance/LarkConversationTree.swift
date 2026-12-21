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
}

enum LarkConversation {
    static let larkID = "com.larksuite.larkApp"
    static let sidebarTexts = ["Sidebar: Dana Example", "Sidebar: Eli Example"]
    static let otherWebAreaText = "Other web area: Fay Example"
    static let messages = ["Lunch at noon?", "Sounds good, which place?", "The noodle shop on Elm Street.", "See you there at 12:15."]
    static let draft = "Draft: remind me about the invoice"
    static let secret = "not-a-real-password-42"

    static let otherChats = ["Chat: Gus Example", "Chat: Hana Example"]

    static func window(mainLandmark: Bool = false, navigation: Bool = false, framed: Bool = true) -> [LarkNode] {
        var body: [LarkNode] = []
        if navigation { body += panes(navigation: true, main: false, at: 11) }
        let shift = mainLandmark ? 1 : 0
        if mainLandmark { body.append(LarkNode(depth: 11, role: kAXGroupRole as String, subrole: "AXLandmarkMain")) }
        body += conversation(at: 11 + shift, framed: framed)
        return window(around: body)
    }

    static func window(around body: [LarkNode]) -> [LarkNode] {
        var nodes = [LarkNode(depth: 0, role: kAXWindowRole as String)]
        nodes.append(LarkNode(depth: 1, role: kAXGroupRole as String))
        for text in sidebarTexts { nodes.append(LarkNode(depth: 2, role: kAXStaticTextRole as String, value: text)) }
        for level in 1...8 { nodes.append(LarkNode(depth: level, role: kAXGroupRole as String)) }
        nodes.append(LarkNode(depth: 9, role: kAXScrollAreaRole as String))
        nodes.append(LarkNode(depth: 10, role: "AXWebArea", focused: true))
        nodes += body
        nodes.append(LarkNode(depth: 4, role: kAXGroupRole as String))
        nodes.append(LarkNode(depth: 5, role: "AXWebArea"))
        nodes.append(LarkNode(depth: 6, role: kAXStaticTextRole as String, value: otherWebAreaText))
        return nodes
    }

    static func panes(navigation: Bool, main: Bool, at depth: Int) -> [LarkNode] {
        guard navigation else { return [] }
        var nodes = [LarkNode(depth: depth, role: kAXGroupRole as String, subrole: "AXLandmarkNavigation")]
        for chat in otherChats { nodes.append(LarkNode(depth: depth + 1, role: kAXStaticTextRole as String, value: chat)) }
        return nodes
    }

    static func conversation(at depth: Int, framed: Bool = true) -> [LarkNode] {
        messageList(at: depth, frame: framed ? LarkGeometry.messages : nil) + composer(at: depth, frame: framed ? LarkGeometry.box : nil)
    }

    static func messageList(at depth: Int, _ texts: [String] = messages, frame: CGRect? = LarkGeometry.messages) -> [LarkNode] {
        var nodes = [LarkNode(depth: depth, role: kAXGroupRole as String, frame: frame)]
        for text in texts {
            for level in 1...7 { nodes.append(LarkNode(depth: depth + level, role: kAXGroupRole as String, frame: frame)) }
            nodes.append(LarkNode(depth: depth + 8, role: kAXStaticTextRole as String, value: text, frame: frame))
        }
        return nodes
    }

    enum ComposerFocus {
        case box, inside, none
    }

    static func composer(at depth: Int, frame: CGRect? = LarkGeometry.box, focus: ComposerFocus = .box) -> [LarkNode] {
        [
            LarkNode(depth: depth, role: kAXGroupRole as String),
            LarkNode(depth: depth + 1, role: kAXTextFieldRole as String, subrole: kAXSecureTextFieldSubrole as String, value: secret),
            LarkNode(depth: depth, role: kAXGroupRole as String, frame: frame),
            LarkNode(depth: depth + 1, role: kAXTextAreaRole as String, value: draft, axFocused: focus == .box, frame: frame),
            LarkNode(depth: depth + 2, role: kAXStaticTextRole as String, value: draft, axFocused: focus == .inside, frame: frame),
        ]
    }

    static func webViewHost(sidebarFirst: Bool = true) -> [LarkNode] {
        var nodes = [LarkNode(depth: 0, role: kAXWindowRole as String), LarkNode(depth: 1, role: kAXGroupRole as String)]
        nodes.append(LarkNode(depth: 2, role: "AXWebArea", focused: true))
        nodes += panes(navigation: true, main: false, at: 3)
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

    static func encoded(_ nodes: [LarkNode]) -> String {
        let lines = nodes.map {
            [String($0.depth), $0.role, $0.subrole, $0.value, $0.focused ? "F" : $0.focusedLater ? "G" : $0.axFocused ? "A" : "", encoded($0.frame)].joined(separator: "\t")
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

    func string(_ element: Int, _ name: String) -> String? {
        let node = nodes[element]
        let text: String
        switch name {
        case kAXRoleAttribute: text = node.role
        case kAXSubroleAttribute: text = node.subrole
        case kAXValueAttribute: text = node.value
        default: text = ""
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func answer(_ element: Int, _ name: String) -> AccessibilityAnswer<String?> { .told(string(element, name)) }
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
