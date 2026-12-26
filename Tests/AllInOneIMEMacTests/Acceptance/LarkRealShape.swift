import ApplicationServices
import CoreGraphics

enum LarkReal {
    static let web = CGRect(x: 711, y: 83, width: 676, height: 738)
    static let otherWeb = CGRect(x: 0, y: 900, width: 600, height: 300)
    static let otherWebText = CGRect(x: 10, y: 910, width: 300, height: 20)
    static let sidebarText = CGRect(x: 20, y: 200, width: 300, height: 20)
    static let header = CGRect(x: 711, y: 83, width: 676, height: 68)
    static let headerText = CGRect(x: 730, y: 100, width: 200, height: 20)
    static let column = CGRect(x: 711, y: 151, width: 676, height: 670)
    static let list = CGRect(x: 711, y: 151, width: 676, height: 600)
    static let toolbar = CGRect(x: 711, y: 751, width: 676, height: 48)
    static let box = CGRect(x: 744, y: 764, width: 353, height: 22)
    static let hint = CGRect(x: 1222, y: 801, width: 145, height: 13)
    static let secure = CGRect(x: 1110, y: 764, width: 100, height: 22)
    static let aboveBox = CGRect(x: 800, y: 160, width: 300, height: 120)
    static let competitor = CGRect(x: 800, y: 160, width: 300, height: 400)
    static let sidebarOverlap = CGRect(x: 411, y: 160, width: 334, height: 300)

    static func row(_ index: Int) -> CGRect {
        CGRect(x: 740, y: 160 + 90 * CGFloat(index), width: 400, height: 40)
    }

    static func lines(_ texts: [String], from first: Int) -> [LarkLine] {
        texts.enumerated().map { LarkLine(text: $0.element, frame: row(first + $0.offset)) }
    }
}

struct LarkLine {
    var text: String
    var frame: CGRect?
}

enum LarkComposerFocus {
    case held, appOnly, none
}

struct LarkParts {
    var lines = LarkReal.lines(LarkConversation.earlier, from: -2) + LarkReal.lines(LarkConversation.messages, from: 0)
    var listSubrole = ""
    var listFrame: CGRect? = LarkReal.list
    var inList: [LarkNode] = []
    var besideList: [LarkNode] = []
    var besideColumn: [LarkNode] = []
    var besidePage: [LarkNode] = []
    var besideBox: [LarkNode] = []
    var afterBranch: [LarkNode] = []
    var inComposer: [LarkNode] = []
    var columnSubrole = ""
    var toolbarSubrole = ""
    var toolbarFrame: CGRect? = LarkReal.toolbar
    var composerSubrole = ""
    var composerFrame: CGRect? = LarkReal.box
    var boxFrame: CGRect? = LarkReal.box
    var focus = LarkComposerFocus.held
    var draft = LarkConversation.draft
    var hint = true
    var header = true
    var list = true
}

extension LarkConversation {
    static func lines(_ texts: [String], from first: Int = 0) -> [LarkLine] { LarkReal.lines(texts, from: first) }

    static func page(at base: Int = 11, _ parts: LarkParts = LarkParts()) -> [LarkNode] {
        var nodes = [group(at: base, frame: LarkReal.web)]
        if parts.header {
            nodes += [group(at: base + 1, frame: LarkReal.header), text(header, at: base + 2, frame: LarkReal.headerText)]
        }
        nodes += shifted(parts.besidePage, by: base + 1)
        nodes += [group(at: base + 1, subrole: parts.columnSubrole, frame: LarkReal.column)]
        nodes += shifted(parts.besideColumn, by: base + 2)
        nodes += [group(at: base + 2, frame: LarkReal.column)]
        nodes += shifted(parts.besideList, by: base + 3)
        if parts.list { nodes += list(at: base + 3, parts) }
        nodes += composerBranch(at: base + 3, parts)
        nodes += shifted(parts.afterBranch, by: base + 3)
        if parts.hint {
            nodes += [group(at: base + 3, frame: LarkReal.hint), text(hint, at: base + 4, frame: LarkReal.hint)]
        }
        return nodes
    }

    static func list(at depth: Int, _ parts: LarkParts) -> [LarkNode] {
        var nodes = [group(at: depth, subrole: parts.listSubrole, frame: parts.listFrame)]
        for line in parts.lines {
            var holder = group(at: depth + 1, frame: line.frame)
            holder.tag = "message"
            var message = text(line.text, at: depth + 2, frame: line.frame)
            message.tag = "message"
            nodes += [holder, message]
        }
        return nodes + shifted(parts.inList, by: depth + 1)
    }

    static func composerBranch(at depth: Int, _ parts: LarkParts) -> [LarkNode] {
        var nodes = [group(at: depth, subrole: parts.toolbarSubrole, frame: parts.toolbarFrame)]
        for offset in 0..<3 {
            let frame = CGRect(x: 1220 + 30 * CGFloat(offset), y: 764, width: 20, height: 20)
            nodes.append(LarkNode(depth: depth + 1, role: kAXButtonRole as String, frame: frame))
        }
        nodes.append(LarkNode(depth: depth + 1, role: kAXTextFieldRole as String, subrole: kAXSecureTextFieldSubrole as String,
                              value: secret, frame: LarkReal.secure))
        nodes += shifted(parts.besideBox, by: depth + 1)
        nodes.append(group(at: depth + 1, frame: parts.boxFrame))
        let held = parts.focus == .held
        nodes.append(LarkNode(depth: depth + 2, role: kAXTextAreaRole as String, subrole: parts.composerSubrole, value: parts.draft,
                              focused: parts.focus != .none, axFocused: held, frame: parts.composerFrame))
        return nodes + shifted(parts.inComposer, by: depth + 3)
    }
}

extension LarkParts {
    static func bare() -> LarkParts {
        var parts = LarkParts()
        parts.header = false
        return parts
    }
}

extension LarkTree {
    static func bare() -> LarkTree { LarkTree(LarkConversation.window(.bare())) }
}
