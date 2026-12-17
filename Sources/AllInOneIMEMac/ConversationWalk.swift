import AllInOneIMECore
import ApplicationServices
import Foundation

/// One walk up from the focused field through Accessibility (`ConversationReader`, `FrontContextReader`), for the text
/// above it and the conversation's name, within the reader's budgets (`tree`: the app's elements, each call bounded by
/// the reader's deadline). Off the main thread. It only gathers what tells whether the field is a conversation's and what
/// was read looks like one (roles, counts, lengths: `ConversationShape`, which decides).
///
/// Nothing is read where the focused element is no field text is typed in, nor in a search field, a toolbar's field or
/// an item edited in a list (`ConversationShape.fieldRefusal`). In a web page (a web area on the way up: Slack's, a
/// browser tab's, Notion's) the static texts before the field, level by level, but no bar's or tabs' (a header), within
/// the field's pane: never past a pane (a dialog, a landmark, a tab panel: Slack's conversation is a dialog beside its
/// sidebar), another pane beside it (a navigation, a complementary one, a dialog) or a resizer, and only the message
/// list once the walk comes to one; a list it comes to after more text than a bar's was read is beside that text, and
/// ends the pane; a composer in a list's item (a thread's) has the items before it for its messages (0.7.7, revision 7: never
/// the sidebar's other conversations, the tab rail or a header). Elsewhere, where apps show messages as other elements (Catalyst's
/// groups of static texts and buttons whose text is in their description, AppKit's table cells), the elements before
/// the field that carry text, level by level toward the window, stopping at the first level that gave any: the list of
/// messages is a sibling of the composer, or of a group around it, nearer than the sidebar's list of other
/// conversations, which is never reached; never past a splitter (another pane of the window: a sidebar, a list of
/// notes), and used only where it looks like a conversation's (`ConversationShape.refusal`: several pieces, no form's
/// fields among them).
///
/// It fails closed (0.7.7, revisions 8 and 9): where the rules it reads by can't be told, nothing is read: the way up
/// doesn't come to the field's window or page (a parent not told in time), or the field's role or subrole or a role on
/// the way up gets no answer while time is left (a busy app's). Any other read it decides by that gets no answer (where a
/// pane ends, a role inside a message, an element's children) stops it there, as the reader's deadline does: what was
/// read nearer the field stays, nothing past it is read, never a guess past a boundary it couldn't tell; in an item
/// before a thread's composer, that item goes too (it may be the thread before's).
///
/// Where what was read is the items of a list (`listRoles`: the first one the walk comes to), each item is a message
/// (`rows`, `ConversationRows`); where some items tell a message's DOM id, only those (Slack's: not its days' dividers
/// and dates, its foreword, its spacer). Elsewhere nothing tells where one message ends: what was read is lines.
public struct ConversationWalk<Tree: AccessibilityTree> {
    public let tree: Tree
    /// The most characters of messages read, and elements visited: `ConversationReader`'s, or the window in front's
    /// (`FrontContextReader`), which reads more.
    public let characters: Int, elements: Int
    private var pieces: [ConversationRows.Piece] = []
    /// The frame of the list whose rows were read: where its texts are across it tells a bubble chat's sides, where the
    /// walk tells them (`sides`, `ConversationRows.messages`).
    private var listFrame: CGRect?
    /// Whether the walk may tell a bubble chat's sides: the window in front's read does for a bubble chat app's
    /// (`ConversationRows.isBubbleChat`), the auto language read never. Never in a page (`sides`).
    public var tellsSides = true
    private var sides: Bool { tellsSides && !inPage }
    private var count = 0, visited = 0, nameVisited = 0, rowsMet = 0
    /// What the walk tells of the field and of what it read, and the form's fields met in the level being read.
    private var shape = ConversationShape(role: nil)
    private var fieldsMet = 0, paneEnded = false
    /// Whether the walk read the rows of a list: the conversation's messages, nothing more is read then.
    private var listRead = false
    /// Whether, reading the items before a thread's composer, the walk came to a field: another thread's composer,
    /// nothing more is read then.
    private var fieldMet = false
    /// Whether the field's role or subrole or a role on the way up got no answer while time was left: nothing is read
    /// then (`decisive`).
    private var unanswered = false
    /// Whether a call ran into the reader's deadline (`AccessibilityAnswer.timeUp`), its clock not past it yet: nothing
    /// more is asked, as once it is.
    private var outOfTime = false
    /// The messages, a row of the list a message (`ConversationRows.messages`), oldest first; nil where what was read is
    /// no list's rows (lines: nothing tells where a message ends) or nothing was.
    public private(set) var rows: [String]?
    /// The conversation's name (`conversationNameIdentifiers`), where the walk came by it.
    public private(set) var name: String?
    /// Why nothing was taken for the messages (`ConversationShape.refusal`), for the log: the field's, or what was read
    /// isn't a conversation's. Nil: it was taken, or nothing was there to read.
    public private(set) var refusal: ConversationShape.Refusal?
    /// Whether another read the walk decides by got no answer while time was left and the walk stopped there, what was
    /// read nearer the field kept (`decisive`): for the log, how often a busy app cuts a read short.
    public private(set) var cutShort = false
    /// Whether the field is in a web page (its title is the page's: a tab's, an Electron app's), and whether it is in a
    /// toolbar outside one (an address bar: no conversation's). Neither where it is no text field: nothing above it is asked.
    public var inPage: Bool { shape.inPage }
    public var inToolbar: Bool { shape.inToolbar }
    /// Whether the focused element is no conversation's field (`ConversationShape.fieldRefusal`): nothing is remembered
    /// for it either.
    public var noConversation: Bool { shape.fieldRefusal != nil }

    public init(tree: Tree, characters: Int = conversationCharacters, elements: Int = conversationElements) {
        (self.tree, self.characters, self.elements) = (tree, characters, elements)
    }

    private var timeUp: Bool { outOfTime || tree.timeUp }
    private var full: Bool {
        count >= characters || visited >= elements - conversationNameElements || timeUp
    }
    /// Whether the walk reads no further: it is full, it read the conversation's list, the field's pane ended, the
    /// thread before the composer's began, or a read got no answer (`heed`).
    private var done: Bool { full || listRead || paneEnded || fieldMet || unanswered || cutShort }
    /// Whether more was read than a bar between a composer and its list ("Ann is typing…", "Replying to Ann", an
    /// attachment's name and size), by its characters all told or by its pieces: a list then is beside what was read (a
    /// list of channels, of conversations), never its messages (0.7.7, revisions 8 and 9).
    private var readBeforeList: Bool { count > conversationTypingCharacters || pieces.count > conversationTypingPieces }

    /// The text of what comes before `field`, nearest first, as far as `characters`, joined oldest first, one
    /// piece a line (a message a line where they are a list's rows: `rows`): from each element above it on the way up,
    /// the siblings before the one on the way, last first, each read depth first from its end. A chat's message list
    /// comes before its composer; its last messages are the nearest. Nil where nothing was read or what was is no
    /// conversation's, where the field is none (`ConversationShape.fieldRefusal`: no name either), and where the field
    /// or the way up couldn't be told in time (`unanswered`). Nothing of a password field.
    public mutating func messages(above field: Tree.Element) -> String? {
        shape.role = decisive(field, kAXRoleAttribute, rules: true)
        shape.subrole = decisive(field, kAXSubroleAttribute, rules: true)
        // A content-editable may tell another role: a field all the same by its selected text range.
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
        // The list's rows are the conversation: what was read nearer the field (a "typing" line) is none of it.
        if listRead { pieces.removeAll { $0.row == nil } }
        guard !pieces.isEmpty else { return nil }
        (shape.pieces, shape.fields) = (pieces.map(\.text.count), fieldsMet)
        if let refused = shape.refusal {
            refusal = refused
            return nil
        }
        rows = listRead ? ConversationRows.messages(pieces, list: listFrame) : nil
        let lines = rows ?? pieces.reversed().map(\.text)
        return String(lines.joined(separator: "\n").suffix(characters))
    }

    /// Reads the levels of `chain` (the field's ancestors, nearest first), the siblings before the one on the way at
    /// each, until the conversation is read: outside a page the first level with text; in one, its list, or the field's
    /// pane. The conversation's name on the way, outside a page.
    private mutating func readLevels(of chain: [(element: Tree.Element, role: String?)], from field: Tree.Element) {
        var reading = true
        var child = field
        for (parent, role) in chain {
            defer { child = parent }
            // The name is a native window's: a page's elements' identifiers are the page's own.
            if !inPage, name == nil { lookForName(in: parent, besides: child) }
            guard reading, !done else {
                if inPage || name != nil || nameVisited >= conversationNameElements || timeUp { break }
                continue
            }
            let before = pieces.count
            fieldsMet = 0
            guard case let .told(siblings) = heed(tree.answer(childrenOf: parent)) else { continue }
            let at = siblings.firstIndex { tree.same($0, child) }
            // A composer in a list's item (a thread's): the items before its own are its messages, unless that item
            // held text before it (a thread among threads: the other items are other threads), back to the first that
            // holds a field (threads one after another in one list: that is the thread before's composer).
            if inPage, let at, role.map(conversationListRoles.contains) == true {
                if !readBeforeList { collectRows(Array(siblings[..<at]), depth: 0, inPage: true, thread: true) }
                paneEnded = true
                continue
            }
            for sibling in siblings[..<(at ?? 0)].reversed() {
                collect(sibling, depth: 0, inPage: inPage, in: Place())
                if done { break }
            }
            // Outside a page, the first level with text is this conversation's; further up are other ones, as is what
            // is past a splitter. In a page, the field's pane ends where a pane does: the next level is another's.
            if inPage {
                if done || decisive(parent, kAXSubroleAttribute).map(conversationPaneSubroles.contains) == true {
                    reading = false
                }
            } else if pieces.count > before || paneEnded {
                reading = false
            }
        }
    }

    /// What a request that points at the window takes of the conversation above `field` (`FrontContextReader`): its
    /// messages, a row a message, and its name; where what was read is no list's rows, its lines, the conversation's all
    /// the same (its latest text goes; the chip says lines, not messages: 0.7.7, revision 7). Nil where
    /// `messages(above:)` reads none.
    public mutating func source(above field: Tree.Element) -> FrontContext.Source? {
        guard let text = messages(above: field) else { return nil }
        if let rows { return .conversation(name: name, messages: rows) }
        return .conversation(name: name, messages: text.components(separatedBy: "\n"), rows: false)
    }

    /// How far up at the most: a page's field is deep below its web area (a thread's composer in a list's item), and one
    /// whose page wasn't reached would go by a native window's rules.
    private static var levels: Int { 48 }

    /// The elements above `field` with their roles, nearest first: up to the page (its web area) where it is in one, else
    /// up to the window (not it); and whether the way up came to either (`whole`). Where it didn't (a parent not told in
    /// time, an element with none, more than `levels`), nothing is read: a page's field would go by a native window's
    /// rules (0.7.7, revision 8).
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

    /// `name` (a role, a subrole) of `element`, where the walk decides by it (`heed`); nil where it has none or got no
    /// answer.
    private mutating func decisive(_ element: Tree.Element, _ name: String, rules: Bool = false) -> String? {
        guard case let .told(value) = heed(tree.answer(element, name), rules: rules) else { return nil }
        return value
    }

    /// `answer`, of a read the walk decides by. Where it is none while time is left (a busy app's), the walk stops there,
    /// as the reader's deadline stops it (`cutShort`): what was read nearer the field stays, nothing past it is read;
    /// where it is one of the rules' (`rules`: the field's role and subrole, a role on the way up), nothing is read at
    /// all (`unanswered`): no rule would be known to read by. A call that ran into the deadline is the deadline's
    /// (`outOfTime`): what was read stays.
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

    /// Where a piece is read: the row of a list it is in (`rowsMet` numbers them), whether it is in a link, and whether
    /// that row is an item before a thread's composer (a field there is another thread's composer: `fieldMet`).
    private struct Place {
        var row: Int?
        var link = false
        var thread = false
    }

    /// `element` and what is in it, depth first from its end: in a page its static texts' values (and in a list's row, a
    /// button's title where nothing is in it: a sender's name), never a bar's or tabs' nor another pane's (`collectPage`);
    /// elsewhere the text of the elements
    /// that carry one (`textRoles`, a button below `depth` 0), counting a form's fields passed by (`fieldsMet`); nothing
    /// from where the field's pane ends on (`paneEnded`: `endsPane`), nothing of a password field. The first list it
    /// comes to (`listRoles`) is read row by row (`collectRows`), unless other text was read before it
    /// (`readBeforeList`): the pane ends there.
    private mutating func collect(_ element: Tree.Element, depth: Int, inPage: Bool, in place: Place) {
        guard !done, depth < 12 else { return }
        visited += 1
        guard case let .told(told) = heed(tree.answer(element, kAXRoleAttribute)) else { return }
        let role = told ?? ""
        if place.thread, conversationThreadFieldRoles.contains(role) {
            fieldMet = true
            return
        }
        // Its subrole, asked once (0.7.7, revision 9): whether it is a password field (one not told is taken for one, and
        // stops the walk: `heed`) and whether it is another pane.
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
           let title = tree.string(element, kAXTitleAttribute) {
            return add(title, place, label: true)
        }
        for child in children.reversed() {
            collect(child, depth: depth + 1, inPage: inPage, in: place)
            if done { return }
        }
    }

    /// In a page, what `element` (of `role` and `subrole`) gives: nothing of a bar, tabs or a menu, nor of another pane
    /// below the level being read (a navigation, a complementary pane, a dialog in a plain group:
    /// `conversationNestedPaneSubroles`, at any depth, 0.7.7, revision 8; at the level's own, `endsPane` ends the field's
    /// pane there); a static text's value. Whether the walk goes into it.
    private mutating func collectPage(_ element: Tree.Element, role: String, subrole: String?, depth: Int,
                                      in place: Place) -> Bool {
        if conversationPageSkippedRoles.contains(role) { return false }
        if role == kAXStaticTextRole as String, let text = tree.string(element, kAXValueAttribute) {
            add(text, place, of: element)
            return false
        }
        return depth == 0 || subrole.map(conversationNestedPaneSubroles.contains) != true
    }

    /// Outside a page, what `element` (of `role` and `subrole`) gives: nothing of another field or a bar (a form's field
    /// counted), the text of one that carries it. Whether the walk goes into it.
    private mutating func collectNative(_ element: Tree.Element, role: String, subrole: String?, depth: Int,
                                        in place: Place) -> Bool {
        if conversationSkippedRoles.contains(role) {
            // A search field among the messages (a chat's own search) is no form's.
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

    /// The rows of a list, its `items` (never a table's columns), last first, each one's pieces read told by its row;
    /// where the items tell a message's DOM id (`messageIDs`), only the items that do. Before a thread's composer
    /// (`thread`), back to the first item that holds a text field or a text area, not it: the thread before's composer, the
    /// items before it that thread's (0.7.7, revision 8: unverified on a real app's view of several threads); an item a
    /// read in it got no answer in goes too (`cutShort`: that field may be further up in it). The conversation, where a
    /// row gave text: nothing more is read (`listRead`).
    private mutating func collectRows(_ items: [Tree.Element], depth: Int, inPage: Bool, thread: Bool = false) {
        let known = messageIDs(items, inPage: inPage)
        var read = false
        // Nothing more is asked of the items once the walk is done (a read got no answer, another thread began).
        for index in items.indices.reversed() where !done {
            var message = true
            if let known { message = ConversationRows.isMessageID(index >= known.scanned ? known.ids[index] : domID(items[index])) }
            // Before a thread's composer, an item that is no message is looked into all the same, for the field it may hold.
            guard message || thread, tree.string(items[index], kAXRoleAttribute) != kAXColumnRole as String else { continue }
            rowsMet += 1
            let before = pieces.count
            collect(items[index], depth: depth + 1, inPage: inPage, in: Place(row: rowsMet, thread: thread))
            if fieldMet || !message || thread && cutShort { drop(from: before) }
            read = read || pieces.count > before
        }
        listRead = read
    }

    /// Whether a list's items tell a message's DOM id: where one of its last `items` (`conversationIDScan` at most, in a
    /// page) does (`ConversationRows.isMessageID`, Slack's), the ids read, from `scanned` on; else nil.
    private mutating func messageIDs(_ items: [Tree.Element], inPage: Bool) -> (ids: [Int: String], scanned: Int)? {
        var ids: [Int: String] = [:]
        for index in items.indices.reversed().prefix(inPage ? conversationIDScan : 0) where !full {
            ids[index] = domID(items[index])
            if ConversationRows.isMessageID(ids[index]) { return (ids, index) }
        }
        return nil
    }

    /// Leaves out the pieces read from `start` on, and their characters: an item before a thread's composer that is no
    /// message, or another thread's.
    private mutating func drop(from start: Int) {
        count -= pieces[start...].reduce(0) { $0 + $1.text.count }
        pieces.removeSubrange(start...)
    }

    /// An item's DOM id, an element visited.
    private mutating func domID(_ item: Tree.Element) -> String? {
        visited += 1
        return tree.string(item, "AXDOMIdentifier")
    }

    /// Whether `element` (of `role` and `subrole`), on the way up beside the field's, ends the field's pane: a splitter;
    /// in a page another pane (`conversationBesideSubroles`) or a resizer (a slider no wider than
    /// `conversationResizerWidth`, or one whose frame isn't told: Slack's, an input not shown; not a voice note's player).
    private func endsPane(_ element: Tree.Element, role: String, subrole: String?, inPage: Bool) -> Bool {
        if ConversationShape.endsPane(role) { return true }
        guard inPage else { return false }
        if role == kAXSliderRole as String { return (tree.frame(of: element)?.width ?? 0) <= conversationResizerWidth }
        return subrole.map(conversationBesideSubroles.contains) == true
    }

    /// A piece read, of `element`: its frame too where it is a row's text, not a link's, and the walk tells sides
    /// (`ConversationRows.side`).
    private mutating func add(_ text: String, _ place: Place, label: Bool = false, of element: Tree.Element? = nil) {
        let frame = place.row == nil || label || place.link || !sides ? nil : element.flatMap { tree.frame(of: $0) }
        pieces.append(ConversationRows.Piece(text: text, row: place.row, link: place.link, label: label, frame: frame))
        count += text.count
    }

    /// An element's text: its value, else its description, else its title (strings only).
    private func text(of element: Tree.Element) -> String? {
        tree.string(element, kAXValueAttribute) ?? tree.string(element, kAXDescriptionAttribute)
            ?? tree.string(element, kAXTitleAttribute)
    }

    /// The conversation's name among `parent`'s children but `child` (the way up), and their children where there are
    /// few (a bar of buttons, not a list): an element whose identifier is one of `conversationNameIdentifiers`, by its
    /// value, else its description.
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

/// The most characters of messages a walk reads, and elements it visits (`conversationNameElements` of them for the
/// conversation's name at most), unless told otherwise (`ConversationReader`'s).
public let conversationCharacters = AutoLanguage.scanned
public let conversationElements = 300
let conversationNameElements = 60

/// The only thing known of particular apps here (a per-app exception, rule 1: the owner approved it on 2026-11-30):
/// the identifiers of the element that shows the conversation's name where the window's title is the app's own.
/// Messages' title over the transcript, WhatsApp's chat header.
let conversationNameIdentifiers: Set<String> = ["ConversationTitle", "NavigationBar_HeaderViewButton"]

/// Outside a page, these carry a message's text (AXValue, else AXDescription, else AXTitle); a button too, but not one
/// that is the field's own sibling (attach, emoji, send): only in a container below it (a message with a link).
private let conversationTextRoles: Set<String> = [kAXStaticTextRole, kAXCellRole, "AXLink", "AXHeading"]
/// Outside a page, never read into: other fields (what the user typed there), and the app's bars and menus.
private let conversationSkippedRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, kAXToolbarRole,
                                                     kAXMenuBarRole, kAXMenuRole, kAXScrollBarRole]
/// In a page, never read into: its bars and menus, and its tabs (a header's: Slack's conversation's tabs, its tab rail).
private let conversationPageSkippedRoles: Set<String> = [kAXToolbarRole, kAXTabGroupRole, kAXMenuBarRole, kAXMenuRole]
/// In a page, a pane's subroles (a dialog, a landmark, a tab panel): what is beside the field's pane is another's (Slack's
/// conversation is a dialog beside its sidebar).
private let conversationPaneSubroles: Set<String> = ["AXApplicationDialog", "AXLandmarkMain", "AXLandmarkComplementary",
                                                     "AXLandmarkNavigation", "AXTabPanel"]
/// In a page, beside the field's pane (on the way up): a pane of these subroles is another's (a navigation's list of
/// conversations, a complementary thread, a dialog). Not the main landmark: it may hold the messages of a composer
/// placed after it.
private let conversationBesideSubroles = conversationPaneSubroles.subtracting(["AXLandmarkMain"])
/// Before a thread's composer, what is another thread's composer: its item and the items before it are that thread's.
private let conversationThreadFieldRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole]
/// In a page, never read into at any depth: another pane (a navigation's list of conversations, a complementary thread,
/// a dialog). Not a tab panel below the level being read: it may hold the field's own messages (a conversation's tabs).
private let conversationNestedPaneSubroles = conversationBesideSubroles.subtracting(["AXTabPanel"])
/// What holds a list's items, each of them a row: a message, where they are a conversation's.
private let conversationListRoles: Set<String> = [kAXListRole, kAXTableRole, kAXOutlineRole, kAXGridRole]
/// The most characters, all told, of what may be read between a composer and its list (a line, a bar: "Ann is typing…",
/// "Replying to Ann").
let conversationTypingCharacters = 60
/// The most pieces of it: a bar's two ("Replying to", "Ann"; a file's name and size). Three short ones are a pane's own
/// lines (an empty new chat's name and greeting), as `ConversationShape.several` counts a conversation's.
let conversationTypingPieces = 2
/// How many of a list's last items are asked for their DOM id at the most, to tell whether its items tell a message's.
let conversationIDScan = 10
/// The widest a page's slider is that is a pane's resizer, not a player's.
let conversationResizerWidth: CGFloat = 8
