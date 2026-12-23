import AllInOneIMECore
import ApplicationServices
import Foundation

public struct ConversationWalk<Tree: AccessibilityTree> {
    public let tree: Tree
    public let characters: Int, elements: Int
    private var pieces: [ConversationRows.Piece] = []
    private var listFrame: CGRect?
    public var tellsSides = true
    public var looksForName = true
    private var sides: Bool { tellsSides && !inPage }
    private var count = 0, visited = 0, nameVisited = 0, rowsMet = 0
    private var shape = ConversationShape(role: nil)
    private var fieldsMet = 0, paneEnded = false
    private var listRead = false
    private var fieldMet = false
    private var unanswered = false
    private var outOfTime = false
    private var wholeRows = false
    private var fieldFrame: CGRect?
    private var rowsBesideField: Set<Int> = []
    private var unfinishedRow: Int?
    private var editsRow = false
    var isMessageRow: ((String?) -> Bool)?
    public private(set) var endedByTime = false
    public private(set) var rows: [String]?
    public private(set) var name: String?
    public private(set) var refusal: ConversationShape.Refusal?
    public private(set) var cutShort = false
    public var inPage: Bool { shape.inPage }
    public var inToolbar: Bool { shape.inToolbar }
    public var noConversation: Bool { shape.fieldRefusal != nil }

    public init(tree: Tree, characters: Int = conversationCharacters, elements: Int = conversationElements) {
        (self.tree, self.characters, self.elements) = (tree, characters, elements)
    }

    private var timeUp: Bool { outOfTime || tree.timeUp }
    private var usedUp: Bool { count >= characters || visited >= elements - conversationNameElements }
    private var full: Bool { usedUp || timeUp }
    private var done: Bool { full || listRead || paneEnded || fieldMet || unanswered || cutShort }
    private var readBeforeList: Bool { count > conversationTypingCharacters || pieces.count > conversationTypingPieces }

    public mutating func messages(above field: Tree.Element) -> String? {
        guard readPieces(above: field) else { return nil }
        rows = listRead ? ConversationRows.messages(pieces, list: listFrame) : nil
        let lines = rows ?? pieces.reversed().map(\.text)
        return String(lines.joined(separator: "\n").suffix(characters))
    }

    public mutating func lastMessages(above field: Tree.Element) -> [ChatTranscript.Message] {
        wholeRows = true
        guard readPieces(above: field), listRead else { return [] }
        let onlyRow = Set(pieces.map(\.row)).count == 1
        if let unfinishedRow, !(onlyRow && count >= characters) { pieces.removeAll { $0.row == unfinishedRow } }
        guard pieces.contains(where: { $0.row.map(rowsBesideField.contains) == true }) else { return [] }
        return newest(ConversationRows.spoken(pieces, list: listFrame))
    }

    private func newest(_ messages: [ChatTranscript.Message]) -> [ChatTranscript.Message] {
        guard var last = messages.last else { return [] }
        last.text = String(last.text.suffix(characters))
        var kept = [last], left = characters - last.text.count
        for message in messages.dropLast().reversed() {
            left -= message.text.count
            guard left >= 0 else { break }
            kept.append(message)
        }
        return kept.reversed()
    }

    private mutating func readPieces(above field: Tree.Element) -> Bool {
        shape.role = decisive(field, kAXRoleAttribute, rules: true)
        shape.subrole = decisive(field, kAXSubroleAttribute, rules: true)
        if wholeRows {
            guard !unanswered, !timeUp, ![shape.role, shape.subrole].contains(kAXSecureTextFieldSubrole as String) else {
                noteTime()
                return false
            }
            fieldFrame = tree.frame(of: field)
            guard fieldFrame != nil else {
                noteTime()
                return false
            }
        }
        shape.selectsText = !shape.isTextField && tree.selectsText(field)
        guard shape.isTextField else {
            refusal = unanswered ? .unanswered : .noTextField
            return false
        }
        let (chain, whole) = ancestors(of: field)
        shape.above = chain.map(\.role)
        if let refused = shape.fieldRefusal {
            refusal = refused
            return false
        }
        guard whole, !unanswered else {
            refusal = .unanswered
            return false
        }
        readLevels(of: chain, from: field)
        if listRead { pieces.removeAll { $0.row == nil } }
        guard !pieces.isEmpty else { return false }
        (shape.pieces, shape.fields) = (pieces.map(\.text.count), fieldsMet)
        if let refused = shape.refusal, !(refused == .notConversation && filledByRows) {
            refusal = refused
            return false
        }
        return true
    }

    private var filledByRows: Bool { wholeRows && listRead && fieldsMet == 0 && count >= characters }

    private mutating func noteTime() { endedByTime = endedByTime || !usedUp && timeUp }

    private mutating func readLevels(of chain: [(element: Tree.Element, role: String?)], from field: Tree.Element) {
        var reading = true
        var child = field
        for (parent, role) in chain {
            defer { child = parent }
            if looksForName, !inPage, name == nil { lookForName(in: parent, besides: child) }
            guard reading, !done else {
                if inPage || !looksForName || name != nil || nameVisited >= conversationNameElements || timeUp { break }
                continue
            }
            let before = pieces.count
            fieldsMet = 0
            guard case let .told(siblings) = heed(tree.answer(childrenOf: parent)) else { continue }
            let at = siblings.firstIndex { tree.same($0, child) }
            if inPage, let at, role.map(conversationListRoles.contains) == true {
                if !readBeforeList { collectRows(Array(siblings[..<at]), depth: 0, inPage: true, thread: true) }
                paneEnded = true
                continue
            }
            for sibling in siblings[..<(at ?? 0)].reversed() {
                collect(sibling, depth: 0, inPage: inPage, in: Place())
                if done { break }
            }
            if inPage {
                if done || decisive(parent, kAXSubroleAttribute).map(conversationPaneSubroles.contains) == true {
                    reading = false
                }
            } else if pieces.count > before || paneEnded {
                reading = false
            }
        }
        if !listRead, !paneEnded { noteTime() }
    }

    public mutating func source(above field: Tree.Element) -> FrontContext.Source? {
        guard let text = messages(above: field) else { return nil }
        if let rows { return .conversation(name: name, messages: rows) }
        return .conversation(name: name, messages: text.components(separatedBy: "\n"), rows: false)
    }

    private static var levels: Int { 48 }

    private mutating func ancestors(of field: Tree.Element) -> (chain: [(element: Tree.Element, role: String?)], whole: Bool) {
        var chain: [(element: Tree.Element, role: String?)] = []
        var current = field
        for _ in 0..<Self.levels {
            guard !timeUp, let parent = tree.parent(of: current) else {
                noteTime()
                return (chain, false)
            }
            let role = decisive(parent, kAXRoleAttribute, rules: true)
            if role == kAXWindowRole as String { return (chain, true) }
            chain.append((parent, role))
            if role == "AXWebArea" { return (chain, true) }
            current = parent
        }
        return (chain, false)
    }

    private mutating func decisive(_ element: Tree.Element, _ name: String, rules: Bool = false) -> String? {
        guard case let .told(value) = heed(tree.answer(element, name), rules: rules) else { return nil }
        return value
    }

    private mutating func heed<Value>(_ answer: AccessibilityAnswer<Value>, rules: Bool = false) -> AccessibilityAnswer<Value> {
        switch answer {
        case .told: break
        case .timeUp:
            outOfTime = true
            endedByTime = true
        case .unanswered:
            if timeUp {
                outOfTime = true
                endedByTime = true
            } else if rules {
                unanswered = true
            } else {
                cutShort = true
            }
        }
        return answer
    }

    private struct Place {
        var row: Int?
        var link = false
        var thread = false
        var sent: Date?
    }

    private mutating func collect(_ element: Tree.Element, depth: Int, inPage: Bool, in place: Place) {
        guard !done, depth < 12 else { return }
        visited += 1
        guard case let .told(told) = heed(tree.answer(element, kAXRoleAttribute)) else { return }
        let role = told ?? ""
        if place.thread, conversationThreadFieldRoles.contains(role) {
            fieldMet = true
            return
        }
        if wholeRows, inPage, place.row != nil, conversationThreadFieldRoles.contains(role) {
            editsRow = true
            return
        }
        guard case let .told(subrole) = heed(tree.answer(element, kAXSubroleAttribute)),
              subrole != kAXSecureTextFieldSubrole as String else { return }
        if depth == 0, endsPane(element, role: role, subrole: subrole, inPage: inPage) {
            paneEnded = true
            return
        }
        var place = place
        place.link = place.link || role == "AXLink"
        let goesInto = inPage ? collectPage(element, role: role, subrole: subrole, depth: depth, in: place)
            : collectNative(element, role: role, subrole: subrole, depth: depth, in: place)
        guard goesInto, !(wholeRows && done) else { return }
        if place.row == nil, conversationListRoles.contains(role) {
            guard !readBeforeList else {
                paneEnded = true
                return
            }
            guard case let .told(items) = heed(tree.answer(childrenOf: element)) else { return }
            if sides { listFrame = tree.frame(of: element) }
            return collectRows(items, depth: depth, inPage: inPage)
        }
        guard case let .told(children) = heed(tree.answer(childrenOf: element)) else { return }
        if inPage, place.row != nil, role == kAXButtonRole as String, children.isEmpty,
           let title = string(element, kAXTitleAttribute) {
            return add(title, place, label: true)
        }
        for child in children.reversed() {
            collect(child, depth: depth + 1, inPage: inPage, in: place)
            if done { return }
        }
    }

    private mutating func collectPage(_ element: Tree.Element, role: String, subrole: String?, depth: Int,
                                      in place: Place) -> Bool {
        if conversationPageSkippedRoles.contains(role) { return false }
        if role == kAXStaticTextRole as String, let text = string(element, kAXValueAttribute) {
            add(text, place, of: element)
            return false
        }
        return depth == 0 || subrole.map(conversationNestedPaneSubroles.contains) != true
    }

    private mutating func collectNative(_ element: Tree.Element, role: String, subrole: String?, depth: Int,
                                        in place: Place) -> Bool {
        if conversationSkippedRoles.contains(role) {
            if ConversationShape.formFieldRoles.contains(role), subrole != ConversationShape.searchSubrole {
                fieldsMet += 1
            }
            return false
        }
        if conversationTextRoles.contains(role) || role == kAXButtonRole as String && depth > 0, let text = text(of: element) {
            add(text, place, of: element)
            return false
        }
        return true
    }

    private mutating func collectRows(_ items: [Tree.Element], depth: Int, inPage: Bool, thread: Bool = false) {
        let known = messageIDs(items, inPage: inPage)
        guard !wholeRows || !thread || known != nil else { return }
        var read = false, messageMet = false
        for index in items.indices.reversed() where !done {
            let id = known.flatMap { index >= $0.scanned ? $0.ids[index] : domID(items[index]) }
            let message = isMessageRow.map { $0(id ?? domID(items[index])) } ?? (known == nil || ConversationRows.isMessageID(id))
            if wholeRows, thread, !message, messageMet { break }
            guard message || thread, string(items[index], kAXRoleAttribute) != kAXColumnRole as String else { continue }
            messageMet = messageMet || message
            rowsMet += 1
            let before = pieces.count
            let beside = wholeRows && rowsBesideField.isEmpty && isBesideField(items[index])
            collect(items[index], depth: depth + 1, inPage: inPage, in: Place(row: rowsMet, thread: thread, sent: ConversationRows.sent(id)))
            let ended = wholeRows && done
            if fieldMet || !message || editsRow || thread && cutShort { drop(from: before) }
            editsRow = false
            read = read || pieces.count > before
            if beside, pieces.count > before { rowsBesideField.insert(rowsMet) }
            if ended {
                unfinishedRow = rowsMet
                noteTime()
                break
            }
            if index > items.startIndex { noteTime() }
        }
        listRead = read
    }

    private func isBesideField(_ row: Tree.Element) -> Bool {
        guard let fieldFrame, let frame = tree.frame(of: row) else { return false }
        return frame.minY < fieldFrame.minY && min(frame.maxX, fieldFrame.maxX) > max(frame.minX, fieldFrame.minX)
    }

    private mutating func messageIDs(_ items: [Tree.Element], inPage: Bool) -> (ids: [Int: String], scanned: Int)? {
        var ids: [Int: String] = [:]
        for index in items.indices.reversed().prefix(inPage ? conversationIDScan : 0) where !full {
            ids[index] = domID(items[index])
            if ConversationRows.isMessageID(ids[index]) { return (ids, index) }
        }
        return nil
    }

    private mutating func drop(from start: Int) {
        count -= pieces[start...].reduce(0) { $0 + $1.text.count }
        pieces.removeSubrange(start...)
    }

    private mutating func domID(_ item: Tree.Element) -> String? {
        visited += 1
        return string(item, "AXDOMIdentifier")
    }

    private func endsPane(_ element: Tree.Element, role: String, subrole: String?, inPage: Bool) -> Bool {
        if ConversationShape.endsPane(role) { return true }
        guard inPage else { return false }
        if role == kAXSliderRole as String { return (tree.frame(of: element)?.width ?? 0) <= conversationResizerWidth }
        return subrole.map(conversationBesideSubroles.contains) == true
    }

    private mutating func add(_ text: String, _ place: Place, label: Bool = false, of element: Tree.Element? = nil) {
        let frame = place.row == nil || label || place.link || !sides ? nil : element.flatMap { tree.frame(of: $0) }
        pieces.append(ConversationRows.Piece(text: text, row: place.row, link: place.link, label: label, frame: frame,
                                             sent: place.sent))
        count += text.count
    }

    private mutating func text(of element: Tree.Element) -> String? {
        for name in [kAXValueAttribute, kAXDescriptionAttribute, kAXTitleAttribute] {
            if let text = string(element, name) { return text }
            if wholeRows, done { return nil }
        }
        return nil
    }

    private mutating func string(_ element: Tree.Element, _ name: String) -> String? {
        wholeRows ? decisive(element, name) : tree.string(element, name)
    }

    private mutating func lookForName(in parent: Tree.Element, besides child: Tree.Element) {
        for element in tree.children(of: parent) where !tree.same(element, child) {
            if let found = nameIfNamed(element) ?? nameAmongFew(in: element) {
                name = found
                return
            }
            if nameVisited >= conversationNameElements || timeUp { return }
        }
    }

    private mutating func nameAmongFew(in element: Tree.Element) -> String? {
        let children = tree.children(of: element)
        nameVisited += 1
        guard children.count <= 8 else { return nil }
        for child in children {
            if let found = nameIfNamed(child) { return found }
            if nameVisited >= conversationNameElements || timeUp { return nil }
        }
        return nil
    }

    private mutating func nameIfNamed(_ element: Tree.Element) -> String? {
        nameVisited += 1
        guard let identifier = tree.string(element, kAXIdentifierAttribute),
              conversationNameIdentifiers.contains(identifier) else { return nil }
        return tree.string(element, kAXValueAttribute) ?? tree.string(element, kAXDescriptionAttribute)
    }
}

public let conversationCharacters = AutoLanguage.scanned
public let conversationElements = 300
let conversationNameElements = 60

let conversationNameIdentifiers: Set<String> = ["ConversationTitle", "NavigationBar_HeaderViewButton"]

private let conversationTextRoles: Set<String> = [kAXStaticTextRole, kAXCellRole, "AXLink", "AXHeading"]
private let conversationSkippedRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, kAXToolbarRole,
                                                     kAXMenuBarRole, kAXMenuRole, kAXScrollBarRole]
private let conversationPageSkippedRoles: Set<String> = [kAXToolbarRole, kAXTabGroupRole, kAXMenuBarRole, kAXMenuRole]
private let conversationPaneSubroles: Set<String> = ["AXApplicationDialog", "AXLandmarkMain", "AXLandmarkComplementary",
                                                     "AXLandmarkNavigation", "AXTabPanel"]
private let conversationBesideSubroles = conversationPaneSubroles.subtracting(["AXLandmarkMain"])
private let conversationThreadFieldRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole]
private let conversationNestedPaneSubroles = conversationBesideSubroles.subtracting(["AXTabPanel"])
private let conversationListRoles: Set<String> = [kAXListRole, kAXTableRole, kAXOutlineRole, kAXGridRole]
let conversationTypingCharacters = 60
let conversationTypingPieces = 2
let conversationIDScan = 10
let conversationResizerWidth: CGFloat = 8
