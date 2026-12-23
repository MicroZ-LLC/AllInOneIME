import AllInOneIMECore
import ApplicationServices
import Foundation

public struct ConversationWalk<Tree: AccessibilityTree> {
    public let tree: Tree
    public let characters: Int, elements: Int
    private var pieces: [ConversationRows.Piece] = []
    private var listFrame: CGRect?, noteList: CGRect?
    public var tellsSides = true
    public var catalystList: CatalystChatList?
    private var besideList: Tree.Element?
    private var ownListMet = false, inOwnList = false
    private var sides: Bool { tellsSides && !inPage }
    private var findsNotes: Bool { inOwnList && catalystList?.rowsHoldBalloons == false }
    private var count = 0, visited = 0, nameVisited = 0, rowsMet = 0
    private var shape = ConversationShape(role: nil)
    private var fieldsMet = 0, paneEnded = false
    private var listRead = false
    private var fieldMet = false
    private var unanswered = false
    private var outOfTime = false
    public private(set) var rows: [String]?
    public private(set) var name: String?
    public private(set) var refusal: ConversationShape.Refusal?
    public private(set) var cutShort = false, newestIsYours = false
    public var inPage: Bool { shape.inPage }
    public var inToolbar: Bool { shape.inToolbar }
    public var noConversation: Bool { shape.fieldRefusal != nil }

    public init(tree: Tree, characters: Int = conversationCharacters, elements: Int = conversationElements) {
        (self.tree, self.characters, self.elements) = (tree, characters, elements)
    }

    private var timeUp: Bool { outOfTime || tree.timeUp }
    private var full: Bool {
        count >= characters || visited >= elements - conversationNameElements || timeUp
    }
    private var done: Bool { full || listRead || paneEnded || fieldMet || unanswered || cutShort }
    private var readBeforeList: Bool { count > conversationTypingCharacters || pieces.count > conversationTypingPieces }

    public mutating func messages(above field: Tree.Element) -> String? {
        shape.role = decisive(field, kAXRoleAttribute, rules: true)
        shape.subrole = decisive(field, kAXSubroleAttribute, rules: true)
        shape.selectsText = !shape.isTextField && tree.selectsText(field)
        guard shape.isTextField else {
            refusal = unanswered ? .unanswered : .noTextField
            return nil
        }
        let (chain, whole) = ancestors(of: field)
        shape.above = chain.map(\.role)
        if let refused = shape.fieldRefusal {
            refusal = refused
            return nil
        }
        guard whole, !unanswered else {
            refusal = .unanswered
            return nil
        }
        readLevels(of: chain, from: field)
        if listRead || ownListMet || catalystList != nil && (cutShort || timeUp) { pieces.removeAll { $0.row == nil } }
        guard !pieces.isEmpty else { return nil }
        (shape.pieces, shape.fields) = (pieces.map(\.text.count), fieldsMet)
        if !ownListMet, let refused = shape.refusal {
            refusal = refused
            return nil
        }
        rows = listRead ? ConversationRows.messages(pieces, list: listFrame) : nil
        newestIsYours = ownListMet && ConversationRows.newestIsMine(pieces, in: listFrame)
        let lines = rows ?? pieces.reversed().map(\.text)
        return String(lines.joined(separator: "\n").suffix(characters))
    }

    private mutating func readLevels(of chain: [(element: Tree.Element, role: String?)], from field: Tree.Element) {
        var reading = true
        var child = field
        for (parent, role) in chain {
            defer { child = parent }
            if !inPage, name == nil { lookForName(in: parent, besides: child) }
            guard reading, !done else {
                if inPage || name != nil || nameVisited >= conversationNameElements || timeUp { break }
                continue
            }
            let before = pieces.count
            (fieldsMet, besideList) = (0, child)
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
            guard !timeUp, let parent = tree.parent(of: current) else { return (chain, false) }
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
        case .timeUp: outOfTime = true
        case .unanswered:
            if timeUp {
                outOfTime = true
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
        guard goesInto else { return }
        let own = !inPage && place.row == nil && isCatalystList(element, role: role)
        guard !cutShort, !outOfTime else { return }
        if place.row == nil, own || conversationListRoles.contains(role) {
            (ownListMet, inOwnList) = (ownListMet || own, own)
            guard own || !readBeforeList else {
                paneEnded = true
                return
            }
            guard case let .told(items) = heed(tree.answer(childrenOf: element)) else { return }
            measure(element)
            collectRows(items, depth: depth, inPage: inPage)
            paneEnded = paneEnded || own && !listRead
            return
        }
        guard case let .told(children) = heed(tree.answer(childrenOf: element)) else { return }
        if inPage, place.row != nil, role == kAXButtonRole as String, children.isEmpty,
           let title = tree.string(element, kAXTitleAttribute) {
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
        if role == kAXStaticTextRole as String, let text = tree.string(element, kAXValueAttribute) {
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
            guard findsNotes, !sides else {
                add(text, place, of: element)
                return false
            }
            for (line, words) in CatalystChatList.typedLines(in: text, role: role).enumerated().reversed() {
                var own = place
                if line > 0 { own.row = place.row.map { -$0 } }
                add(words, own, of: element)
            }
            return false
        }
        return true
    }

    private mutating func collectRows(_ items: [Tree.Element], depth: Int, inPage: Bool, thread: Bool = false) {
        let known = messageIDs(items, inPage: inPage)
        var read = false
        for index in items.indices.reversed() where !done {
            let id = known.flatMap { index >= $0.scanned ? $0.ids[index] : domID(items[index]) }
            let message = known == nil || ConversationRows.isMessageID(id)
            guard message || thread, tree.string(items[index], kAXRoleAttribute) != kAXColumnRole as String else { continue }
            rowsMet += 1
            let before = pieces.count
            let place = Place(row: rowsMet, thread: thread, sent: ConversationRows.sent(id))
            if inOwnList, catalystList?.rowsHoldBalloons == true {
                collectBalloons(in: items[index], depth: depth + 1, in: place)
            } else {
                collect(items[index], depth: depth + 1, inPage: inPage, in: place)
                if findsNotes { markNote(from: before) }
            }
            if fieldMet || !message || thread && cutShort || standsBelowTheMessages { drop(from: before) }
            read = read || pieces.count > before
        }
        listRead = read
    }

    private mutating func markNote(from start: Int) {
        if timeUp, pieces[start...].contains(where: { $0.frame == nil }) { return drop(from: start) }
        guard let noteList, ConversationRows.standsInTheMiddle(pieces[start...], of: noteList) else { return }
        guard sides else { return drop(from: start) }
        for index in start..<pieces.count { pieces[index].label = true }
    }

    private var standsBelowTheMessages: Bool { inOwnList && pieces.allSatisfy { $0.row == nil || $0.label } }

    private mutating func isCatalystList(_ element: Tree.Element, role: String) -> Bool {
        guard let catalystList, role == kAXGroupRole as String,
              case let .told(identifier) = heed(tree.answer(element, kAXIdentifierAttribute)) else { return false }
        return identifier == catalystList.identifier
    }

    private mutating func measure(_ list: Tree.Element) {
        if sides { listFrame = frame(ofList: list) }
        if findsNotes { noteList = listFrame ?? tree.frame(of: list) }
    }

    private func frame(ofList list: Tree.Element) -> CGRect? {
        guard inOwnList, catalystList?.rowsHoldBalloons == true, let besideList else { return tree.frame(of: list) }
        return tree.frame(of: besideList)
    }

    private mutating func collectBalloons(in row: Tree.Element, depth: Int, in place: Place) {
        visited += 1
        guard case let .told(children) = heed(tree.answer(childrenOf: row)) else { return }
        for child in children.reversed() where !done {
            visited += 1
            guard tellsSides else {
                if let words = words(inBalloon: child) { add(words, place) }
                continue
            }
            guard case let .told(role) = heed(tree.answer(child, kAXRoleAttribute)),
                  case let .told(text) = heed(tree.answer(child, kAXDescriptionAttribute)) else { return }
            if let text {
                add(text, place, label: CatalystChatList.isNote(role), of: child)
            } else {
                collect(child, depth: depth + 1, inPage: false, in: place)
            }
        }
    }

    private func words(inBalloon balloon: Tree.Element) -> String? {
        tree.children(of: balloon).first { tree.string($0, kAXRoleAttribute) == kAXTextAreaRole as String }
            .flatMap { tree.string($0, kAXValueAttribute) }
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
        return tree.string(item, "AXDOMIdentifier")
    }

    private func endsPane(_ element: Tree.Element, role: String, subrole: String?, inPage: Bool) -> Bool {
        if ConversationShape.endsPane(role) { return true }
        guard inPage else { return false }
        if role == kAXSliderRole as String { return (tree.frame(of: element)?.width ?? 0) <= conversationResizerWidth }
        return subrole.map(conversationBesideSubroles.contains) == true
    }

    private mutating func add(_ text: String, _ place: Place, label: Bool = false, of element: Tree.Element? = nil) {
        let framed = place.row != nil && !label && !place.link && (sides || findsNotes)
        let frame = framed ? element.flatMap { tree.frame(of: $0) } : nil
        pieces.append(ConversationRows.Piece(text: text, row: place.row, link: place.link, label: label, frame: frame,
                                             sent: place.sent))
        count += text.count
    }

    private func text(of element: Tree.Element) -> String? {
        tree.string(element, kAXValueAttribute) ?? tree.string(element, kAXDescriptionAttribute)
            ?? tree.string(element, kAXTitleAttribute)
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
