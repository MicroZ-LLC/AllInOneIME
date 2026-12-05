import AllInOneIMEMac
import ApplicationServices
import Foundation

/// An Accessibility tree read from a real app and redacted, standing in for the app's elements in the walks over the
/// window in front (`ConversationWalk`, `FrontWindowWalk`), as the dump tool wrote it (FrontContextFixtures): an element a
/// line, indented two spaces a level, `Role[/Subrole]`, then `dom=` (its DOM classes), `id=` (its DOM id), its frame
/// `(x,y,w,h)`, and its strings (`val=`, `title=`, `desc=`, `help=`, `url=`), each only as its shape: `T<length>|nl=<line
/// breaks>` (`-`: not a string). `<== FOCUSED` marks the focused element. Each shape becomes a made-up text of that
/// length that names where it is: "v12···" for the value of the 12th element (one-based), "t" a title, "d" a
/// description; `token(_:)` finds them again in what a walk read.
struct FixtureTree: AccessibilityTree {
    struct Node {
        var role: String
        var strings: [String: String] = [:]
        var frame: CGRect?
        var classes = ""
        var parent: Int?
        var children: [Int] = []
    }

    /// How many times the walk asked an element's DOM id, and each element's string by name (keyed by `key`).
    final class Reads {
        var domIDs = 0
        var asked: [String: Int] = [:]
    }

    private(set) var nodes: [Node] = []
    private(set) var focused: Int?
    let reads = Reads()
    /// The reads that get no answer (none in time, as a busy app's): `name` of an element (`kAXParentAttribute`: its
    /// parent, `kAXChildrenAttribute`: its children), keyed by `key`; and the one the reader's deadline ends
    /// (`runOutOfTime`).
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
            default:
                if let (name, letter) = names[pair[0]], let text = text(pair[1], letter: letter, index: index) {
                    node.strings[name] = text
                }
            }
        }
        return node
    }

    /// The made-up text of a shape `T<length>|nl=<breaks>`: "v12" padded with "·" to its length, its line breaks at its
    /// end (a blank composer's value is its one line break).
    private static func text(_ shape: String, letter: String, index: Int) -> String? {
        guard shape.hasPrefix("T") else { return nil }
        let parts = shape.dropFirst().split(separator: "|")
        guard let length = parts.first.flatMap({ Int($0) }) else { return nil }
        let breaks = parts.dropFirst().first.flatMap { Int($0.dropFirst(3)) } ?? 0
        let tag = Self.token(letter, index + 1)
        let words = length - breaks <= 0 ? "" : tag + String(repeating: "·", count: max(0, length - breaks - tag.count))
        return words + String(repeating: "\n", count: breaks)
    }

    /// The text made up for a string of the `number`th element (one-based): "v" its value, "t" its title, "d" its
    /// description.
    static func token(_ letter: String, _ number: Int) -> String { "\(letter)\(number)" }

    /// The elements a walk's text names (`token`), by number (one-based).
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

    /// The first element whose DOM classes contain `name`, else nil.
    func first(class name: String) -> Int? {
        nodes.indices.first { nodes[$0].classes.split(separator: ".").contains { $0 == name } }
    }

    /// The first element of `role` (and `subrole` where given).
    func first(role: String, subrole: String? = nil) -> Int? {
        nodes.indices.first { nodes[$0].role == role && (subrole == nil || nodes[$0].strings[kAXSubroleAttribute] == subrole) }
    }

    /// `element` and every element in it, by number (one-based, as `token` names them).
    func numbers(in element: Int) -> Set<Int> {
        nodes[element].children.reduce(into: [element + 1]) { $0.formUnion(numbers(in: $1)) }
    }

    /// Changes `name` of `element` (a text the shape couldn't tell: the same as another's, a document's lines).
    mutating func set(_ name: String, of element: Int, to value: String) { nodes[element].strings[name] = value }

    /// Leaves the read of `name` of `element` (`kAXParentAttribute`: its parent) unanswered, as a busy app's that took more
    /// than its time.
    mutating func leaveUnanswered(_ name: String, of element: Int) { unanswered.insert(Self.key(element, name)) }

    /// Makes the read of `name` of `element` the one the reader's deadline ends: it gets no answer, its own timeout the
    /// deadline's (`.timeUp`), while the clock (`timeUp`) doesn't tell it yet (Accessibility's timer a little early).
    mutating func runOutOfTime(at name: String, of element: Int) { timeUpAt = Self.key(element, name) }

    private static func key(_ element: Int, _ name: String) -> String { "\(element) \(name)" }

    // MARK: AccessibilityTree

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
