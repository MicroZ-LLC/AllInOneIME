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
/// browser tab's, Notion's) the static texts before the field up to the page, as always. Elsewhere, where apps show messages as other elements (Catalyst's groups of static texts and
/// buttons whose text is in their description, AppKit's table cells), the elements before the field that carry text,
/// level by level toward the window, stopping at the first level that gave any: the list of messages is a sibling of the
/// composer, or of a group around it, nearer than the sidebar's list of other conversations, which is never reached;
/// never past a splitter (another pane of the window: a sidebar, a list of notes), and used only where it looks like a
/// conversation's (`ConversationShape.refusal`: several pieces, no form's fields among them).
public struct ConversationWalk<Tree: AccessibilityTree> {
    public let tree: Tree
    /// The most characters of messages read, and elements visited: `ConversationReader`'s, or the window in front's
    /// (`FrontContextReader`), which reads more.
    public let characters: Int, elements: Int
    private var texts: [String] = []
    private var count = 0, visited = 0, nameVisited = 0
    /// What the walk tells of the field and of what it read, and the form's fields met in the level being read.
    private var shape = ConversationShape(role: nil)
    private var fieldsMet = 0, paneEnded = false
    /// The conversation's name (`conversationNameIdentifiers`), where the walk came by it.
    public private(set) var name: String?
    /// Why nothing was taken for the messages (`ConversationShape.refusal`), for the log: the field's, or what was read
    /// isn't a conversation's. Nil: it was taken, or nothing was there to read.
    public private(set) var refusal: ConversationShape.Refusal?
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

    private var timeUp: Bool { tree.timeUp }
    private var full: Bool {
        count >= characters || visited >= elements - conversationNameElements || timeUp
    }

    /// The text of what comes before `field`, nearest first, as far as `characters`, joined oldest first, one
    /// piece a line: from each element above it on the way up, the siblings before the one on the way, last first, each
    /// read depth first from its end. A chat's message list comes before its composer; its last messages are the
    /// nearest. Nil where nothing was read or what was is no conversation's, and where the field is none
    /// (`ConversationShape.fieldRefusal`: no name either). Nothing of a password field.
    public mutating func messages(above field: Tree.Element) -> String? {
        shape.role = tree.string(field, kAXRoleAttribute)
        shape.subrole = tree.string(field, kAXSubroleAttribute)
        // A content-editable may tell another role: a field all the same by its selected text range.
        shape.selectsText = !shape.isTextField && tree.selectsText(field)
        guard shape.isTextField else {
            refusal = .noTextField
            return nil
        }
        let chain = ancestors(of: field)
        shape.above = chain.map(\.role)
        if let refused = shape.fieldRefusal {
            refusal = refused
            return nil
        }
        var reading = true
        var child = field
        for (parent, _) in chain {
            defer { child = parent }
            // The name is a native window's: a page's elements' identifiers are the page's own.
            if !inPage, name == nil { lookForName(in: parent, besides: child) }
            guard reading, !full else {
                if inPage || name != nil || nameVisited >= conversationNameElements || timeUp { break }
                continue
            }
            let before = texts.count
            fieldsMet = 0
            let siblings = tree.children(of: parent)
            if let at = siblings.firstIndex(where: { tree.same($0, child) }) {
                for sibling in siblings[..<at].reversed() {
                    collect(sibling, depth: 0, inPage: inPage)
                    if full || paneEnded { break }
                }
            }
            // Outside a page, the first level with text is this conversation's; further up are other ones, as is what
            // is past a splitter.
            if !inPage, texts.count > before || paneEnded { reading = false }
        }
        guard !texts.isEmpty else { return nil }
        (shape.pieces, shape.fields) = (texts.map(\.count), fieldsMet)
        if let refused = shape.refusal {
            refusal = refused
            return nil
        }
        return String(texts.reversed().joined(separator: "\n").suffix(characters))
    }

    /// The elements above `field` with their roles, nearest first: up to the page (its web area) where it is in one, else
    /// up to the window (not it).
    /// How far up at the most: a page's field is deep below its web area (a thread's composer in a list's item), and one
    /// whose page wasn't reached would go by a native window's rules.
    private static var levels: Int { 48 }

    private func ancestors(of field: Tree.Element) -> [(element: Tree.Element, role: String?)] {
        var chain: [(element: Tree.Element, role: String?)] = []
        var current = field
        for _ in 0..<Self.levels {
            guard let parent = tree.parent(of: current) else { break }
            let role = tree.string(parent, kAXRoleAttribute)
            if role == kAXWindowRole as String { break }
            chain.append((parent, role))
            if role == "AXWebArea" { break }
            current = parent
        }
        return chain
    }

    /// `element` and what is in it, depth first from its end: in a page its static texts' values; elsewhere the text of
    /// the elements that carry one (`textRoles`, a button below `depth` 0), counting a form's fields passed by
    /// (`fieldsMet`), and nothing from a splitter on (`paneEnded`: the field's pane ends there).
    private mutating func collect(_ element: Tree.Element, depth: Int, inPage: Bool) {
        guard !full, depth < 12 else { return }
        visited += 1
        let role = tree.string(element, kAXRoleAttribute) ?? ""
        if !inPage, depth == 0, ConversationShape.endsPane(role) {
            paneEnded = true
            return
        }
        if tree.isSecure(element) { return }
        if inPage {
            if role == kAXStaticTextRole as String, let text = tree.string(element, kAXValueAttribute) {
                add(text)
                return
            }
        } else {
            if conversationSkippedRoles.contains(role) {
                // A search field among the messages (a chat's own search) is no form's.
                if ConversationShape.formFieldRoles.contains(role),
                   tree.string(element, kAXSubroleAttribute) != ConversationShape.searchSubrole {
                    fieldsMet += 1
                }
                return
            }
            if conversationTextRoles.contains(role) || role == kAXButtonRole as String && depth > 0, let text = text(of: element) {
                add(text)
                return
            }
        }
        for child in tree.children(of: element).reversed() {
            collect(child, depth: depth + 1, inPage: inPage)
            if full { return }
        }
    }

    private mutating func add(_ text: String) {
        texts.append(text)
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
