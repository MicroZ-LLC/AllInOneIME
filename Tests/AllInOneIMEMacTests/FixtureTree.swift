import AllInOneIMEMac
import ApplicationServices
import Foundation

struct FixtureTree: AccessibilityTree {
    struct Node {
        var role: String
        var strings: [String: String] = [:]
        var frame: CGRect?
        var classes = ""
        var parent: Int?
        var children: [Int] = []
    }

    final class Reads {
        var domIDs = 0
        var asked: [String: Int] = [:]
    }

    private(set) var nodes: [Node] = []
    private(set) var focused: Int?
    let reads = Reads()
    private var unanswered: Set<String> = []
    private var timeUpAt: String?

    init(_ dump: String) {
        var stack: [(depth: Int, index: Int)] = []
        for line in dump.split(separator: "\n") where !line.hasPrefix("#") && !line.allSatisfy(\.isWhitespace) {
            let depth = line.prefix { $0 == " " }.count / 2
            let index = nodes.count
            var node = Self.node(line.trimmingCharacters(in: .whitespaces), index: index)
            while let last = stack.last, last.depth >= depth { stack.removeLast() }
            if let parent = stack.last?.index {
                node.parent = parent
                nodes[parent].children.append(index)
            }
            if line.contains("<== FOCUSED") { focused = index }
            nodes.append(node)
            stack.append((depth, index))
        }
    }

    private static func node(_ line: String, index: Int) -> Node {
        let tokens = line.split(separator: " ").map(String.init)
        let roles = tokens[0].split(separator: "/").map(String.init)
        var node = Node(role: roles[0])
        node.strings[kAXRoleAttribute] = roles[0]
        if roles.count > 1 { node.strings[kAXSubroleAttribute] = roles[1] }
        let names = ["val": (kAXValueAttribute, "v"), "title": (kAXTitleAttribute, "t"), "desc": (kAXDescriptionAttribute, "d"),
                     "help": (kAXHelpAttribute, "h"), "url": ("AXURL", "u")]
        for token in tokens.dropFirst() {
            if token.hasPrefix("("), token.hasSuffix(")") {
                let numbers = token.dropFirst().dropLast().split(separator: ",").compactMap { Double($0) }
                if numbers.count == 4 { node.frame = CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3]) }
                continue
            }
            let pair = token.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            guard pair.count == 2 else { continue }
            switch pair[0] {
            case "dom": node.classes = pair[1]
            case "id": node.strings["AXDOMIdentifier"] = pair[1]
            case "titled": node.strings[kAXTitleAttribute] = pair[1]
            case "described": node.strings[kAXDescriptionAttribute] = pair[1]
            default:
                if let (name, letter) = names[pair[0]], let text = text(pair[1], letter: letter, index: index) {
                    node.strings[name] = text
                }
            }
        }
        return node
    }

    private static func text(_ shape: String, letter: String, index: Int) -> String? {
        guard shape.hasPrefix("T") else { return nil }
        let parts = shape.dropFirst().split(separator: "|")
        guard let length = parts.first.flatMap({ Int($0) }) else { return nil }
        let breaks = parts.dropFirst().first.flatMap { Int($0.dropFirst(3)) } ?? 0
        let tag = Self.token(letter, index + 1)
        let words = length - breaks <= 0 ? "" : tag + String(repeating: "·", count: max(0, length - breaks - tag.count))
        return words + String(repeating: "\n", count: breaks)
    }

    static func token(_ letter: String, _ number: Int) -> String { "\(letter)\(number)" }

    static func elements(in text: String) -> Set<Int> {
        var found: Set<Int> = []
        let scalars = Array(text)
        var index = 0
        while index < scalars.count {
            if "vtdhu".contains(scalars[index]), index + 1 < scalars.count, scalars[index + 1].isNumber,
               index == 0 || !scalars[index - 1].isLetter && !scalars[index - 1].isNumber {
                var end = index + 1
                while end < scalars.count, scalars[end].isNumber { end += 1 }
                if let number = Int(String(scalars[index + 1..<end])) { found.insert(number) }
                index = end
            } else {
                index += 1
            }
        }
        return found
    }

    func first(class name: String) -> Int? {
        nodes.indices.first { nodes[$0].classes.split(separator: ".").contains { $0 == name } }
    }

    func first(role: String, subrole: String? = nil) -> Int? {
        nodes.indices.first { nodes[$0].role == role && (subrole == nil || nodes[$0].strings[kAXSubroleAttribute] == subrole) }
    }

    func numbers(in element: Int) -> Set<Int> {
        nodes[element].children.reduce(into: [element + 1]) { $0.formUnion(numbers(in: $1)) }
    }

    mutating func set(_ name: String, of element: Int, to value: String) { nodes[element].strings[name] = value }

    mutating func leaveUnanswered(_ name: String, of element: Int) { unanswered.insert(Self.key(element, name)) }

    mutating func runOutOfTime(at name: String, of element: Int) { timeUpAt = Self.key(element, name) }

    private static func key(_ element: Int, _ name: String) -> String { "\(element) \(name)" }

    var timeUp: Bool { false }

    func string(_ element: Int, _ name: String) -> String? {
        if name == "AXDOMIdentifier" { reads.domIDs += 1 }
        reads.asked[Self.key(element, name), default: 0] += 1
        guard !unanswered.contains(Self.key(element, name)), timeUpAt != Self.key(element, name),
              let text = nodes[element].strings[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    func answer(_ element: Int, _ name: String) -> AccessibilityAnswer<String?> {
        if timeUpAt == Self.key(element, name) { return .timeUp }
        return unanswered.contains(Self.key(element, name)) ? .unanswered : .told(string(element, name))
    }

    func strings(_ element: Int, _ names: [String]) -> [String: String] { nodes[element].strings.filter { names.contains($0.key) } }
    func parent(of element: Int) -> Int? { unanswered.contains(Self.key(element, kAXParentAttribute)) ? nil : nodes[element].parent }
    func children(of element: Int) -> [Int] {
        unanswered.contains(Self.key(element, kAXChildrenAttribute)) ? [] : nodes[element].children
    }

    func answer(childrenOf element: Int) -> AccessibilityAnswer<[Int]> {
        unanswered.contains(Self.key(element, kAXChildrenAttribute)) ? .unanswered : .told(nodes[element].children)
    }
    func frame(of element: Int) -> CGRect? { nodes[element].frame }

    func visibleText(of element: Int) -> String? {
        PageNode.fieldRoles.contains(nodes[element].role) ? nodes[element].strings[kAXValueAttribute] : nil
    }

    func selectsText(_ element: Int) -> Bool { PageNode.fieldRoles.contains(nodes[element].role) }
    func same(_ element: Int, _ other: Int) -> Bool { element == other }
}
