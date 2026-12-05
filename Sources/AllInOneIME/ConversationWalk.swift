import AllInOneIMECore
import ApplicationServices
import Foundation

/// One walk up from the focused field through Accessibility (`ConversationReader`), for the text above it and the
/// conversation's name, within the reader's budgets. Off the main thread. It only gathers what tells whether the field
/// is a conversation's and what was read looks like one (roles, counts, lengths: `ConversationShape`, which decides).
///
/// Nothing is read where the focused element is no field text is typed in, nor in a search field, a toolbar's field or
/// an item edited in a list (`ConversationShape.fieldRefusal`). In a web page (a web area on the way up: Slack's, a
/// browser tab's, Notion's) the static texts before the field up to the page, as always. Elsewhere, where apps show messages as other elements (Catalyst's groups of static texts and
/// buttons whose text is in their description, AppKit's table cells), the elements before the field that carry text,
/// level by level toward the window, stopping at the first level that gave any: the list of messages is a sibling of the
/// composer, or of a group around it, nearer than the sidebar's list of other conversations, which is never reached;
/// never past a splitter (another pane of the window: a sidebar, a list of notes), and used only where it looks like a
/// conversation's (`ConversationShape.refusal`: several pieces, no form's fields among them).
struct ConversationWalk {
    let deadline: TimeInterval
    /// The most characters of messages read, and elements visited: `ConversationReader`'s, or the window in front's
    /// (`FrontContextReader`), which reads more.
    let characters: Int, elements: Int
    private var texts: [String] = []
    private var count = 0, visited = 0, nameVisited = 0
    /// What the walk tells of the field and of what it read, and the form's fields met in the level being read.
    private var shape = ConversationShape(role: nil)
    private var fieldsMet = 0, paneEnded = false
    /// The conversation's name (`ConversationReader.nameIdentifiers`), where the walk came by it.
    private(set) var name: String?
    /// Why nothing was taken for the messages (`ConversationShape.refusal`), for the log: the field's, or what was read
    /// isn't a conversation's. Nil: it was taken, or nothing was there to read.
    private(set) var refusal: ConversationShape.Refusal?
    /// Whether the field is in a web page (its title is the page's: a tab's, an Electron app's), and whether it is in a
    /// toolbar outside one (an address bar: no conversation's). Neither where it is no text field: nothing above it is asked.
    var inPage: Bool { shape.inPage }
    var inToolbar: Bool { shape.inToolbar }
    /// Whether the focused element is no conversation's field (`ConversationShape.fieldRefusal`): nothing is remembered
    /// for it either.
    var noConversation: Bool { shape.fieldRefusal != nil }

    init(deadline: TimeInterval, characters: Int = ConversationReader.messageCharacters,
         elements: Int = ConversationReader.elementLimit) {
        (self.deadline, self.characters, self.elements) = (deadline, characters, elements)
    }

    /// Outside a page, these carry a message's text (AXValue, else AXDescription, else AXTitle); a button too, but not
    /// one that is the field's own sibling (attach, emoji, send): only in a container below it (a message with a link).
    private static let textRoles: Set<String> = [kAXStaticTextRole, kAXCellRole, "AXLink", "AXHeading"]
    /// Outside a page, never read into: other fields (what the user typed there), and the app's bars and menus.
    private static let skippedRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, kAXToolbarRole,
                                                    kAXMenuBarRole, kAXMenuRole, kAXScrollBarRole]

    private var timeUp: Bool { ProcessInfo.processInfo.systemUptime >= deadline }
    private var full: Bool {
        count >= characters || visited >= elements - ConversationReader.nameElements || timeUp
    }

    /// The text of what comes before `field`, nearest first, as far as `characters`, joined oldest first, one
    /// piece a line: from each element above it on the way up, the siblings before the one on the way, last first, each
    /// read depth first from its end. A chat's message list comes before its composer; its last messages are the
    /// nearest. Nil where nothing was read or what was is no conversation's, and where the field is none
    /// (`ConversationShape.fieldRefusal`: no name either). Nothing of a password field.
    mutating func messages(above field: AXUIElement) -> String? {
        shape.role = ConversationReader.string(field, kAXRoleAttribute, by: deadline)
        shape.subrole = ConversationReader.string(field, kAXSubroleAttribute, by: deadline)
        // A content-editable may tell another role: a field all the same by its selected text range.
        shape.selectsText = !shape.isTextField && ConversationReader.selectsText(field, by: deadline)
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
                if inPage || name != nil || nameVisited >= ConversationReader.nameElements || timeUp { break }
                continue
            }
            let before = texts.count
            fieldsMet = 0
            let siblings = ConversationReader.children(parent, by: deadline)
            if let at = siblings.firstIndex(where: { CFEqual($0, child) }) {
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
    private static let levels = 48

    private func ancestors(of field: AXUIElement) -> [(element: AXUIElement, role: String?)] {
        var chain: [(element: AXUIElement, role: String?)] = []
        var current = field
        for _ in 0..<Self.levels {
            guard let parent = ConversationReader.element(current, kAXParentAttribute, by: deadline) else { break }
            let role = ConversationReader.string(parent, kAXRoleAttribute, by: deadline)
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
    private mutating func collect(_ element: AXUIElement, depth: Int, inPage: Bool) {
        guard !full, depth < 12 else { return }
        visited += 1
        let role = ConversationReader.string(element, kAXRoleAttribute, by: deadline) ?? ""
        if !inPage, depth == 0, ConversationShape.endsPane(role) {
            paneEnded = true
            return
        }
        if ConversationReader.isSecure(element, by: deadline) { return }
        if inPage {
            if role == kAXStaticTextRole as String, let text = ConversationReader.string(element, kAXValueAttribute, by: deadline) {
                add(text)
                return
            }
        } else {
            if Self.skippedRoles.contains(role) {
                // A search field among the messages (a chat's own search) is no form's.
                if ConversationShape.formFieldRoles.contains(role),
                   ConversationReader.string(element, kAXSubroleAttribute, by: deadline) != ConversationShape.searchSubrole {
                    fieldsMet += 1
                }
                return
            }
            if Self.textRoles.contains(role) || role == kAXButtonRole as String && depth > 0, let text = text(of: element) {
                add(text)
                return
            }
        }
        for child in ConversationReader.children(element, by: deadline).reversed() {
            collect(child, depth: depth + 1, inPage: inPage)
            if full { return }
        }
    }

    private mutating func add(_ text: String) {
        texts.append(text)
        count += text.count
    }

    /// An element's text: its value, else its description, else its title (strings only).
    private func text(of element: AXUIElement) -> String? {
        ConversationReader.string(element, kAXValueAttribute, by: deadline)
            ?? ConversationReader.string(element, kAXDescriptionAttribute, by: deadline)
            ?? ConversationReader.string(element, kAXTitleAttribute, by: deadline)
    }

    /// The conversation's name among `parent`'s children but `child` (the way up), and their children where there are
    /// few (a bar of buttons, not a list): an element whose identifier is one of `nameIdentifiers`, by its value, else
    /// its description.
    private mutating func lookForName(in parent: AXUIElement, besides child: AXUIElement) {
        for element in ConversationReader.children(parent, by: deadline) where !CFEqual(element, child) {
            if let found = nameIfNamed(element) ?? nameAmongFew(in: element) {
                name = found
                return
            }
            if nameVisited >= ConversationReader.nameElements || timeUp { return }
        }
    }

    private mutating func nameAmongFew(in element: AXUIElement) -> String? {
        let children = ConversationReader.children(element, by: deadline)
        nameVisited += 1
        guard children.count <= 8 else { return nil }
        for child in children {
            if let found = nameIfNamed(child) { return found }
            if nameVisited >= ConversationReader.nameElements || timeUp { return nil }
        }
        return nil
    }

    private mutating func nameIfNamed(_ element: AXUIElement) -> String? {
        nameVisited += 1
        guard let identifier = ConversationReader.string(element, kAXIdentifierAttribute, by: deadline),
              ConversationReader.nameIdentifiers.contains(identifier) else { return nil }
        return ConversationReader.string(element, kAXValueAttribute, by: deadline)
            ?? ConversationReader.string(element, kAXDescriptionAttribute, by: deadline)
    }
}
