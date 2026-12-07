import Foundation

/// What the shell's walk up from the focused element tells of where it is and of the text it read above it
/// (`ConversationRead.messages`): roles and subroles, counts and lengths, never the text. Roles are Accessibility's
/// names ("AXTextArea", "AXRow"); another platform tells its own as these. Whether that text is taken for the
/// conversation's last messages is decided here, the same on every platform (`refusal`).
public struct ConversationShape: Equatable, Sendable {
    /// The focused element's role and subrole, and whether it tells a selected text range.
    public var role: String?
    public var subrole: String?
    public var selectsText: Bool
    /// The roles of the elements above it, nearest first: up to the page (its web area) where it is in one, else up to
    /// the window (not it).
    public var above: [String?]
    /// What was read above it: each piece's length, and how many of a form's fields (`formFieldRoles`) were passed by
    /// among them.
    public var pieces: [Int]
    public var fields: Int

    public init(role: String?, subrole: String? = nil, selectsText: Bool = false, above: [String?] = [],
                pieces: [Int] = [], fields: Int = 0) {
        self.role = role
        self.subrole = subrole
        self.selectsText = selectsText
        self.above = above
        self.pieces = pieces
        self.fields = fields
    }

    /// Why nothing is taken for the conversation's messages, for the log.
    public enum Refusal: String, Sendable {
        case noTextField = "no text field"
        case searchField = "a search field"
        case toolbar = "a toolbar's field"
        case listItem = "an item in a list"
        case notConversation = "no conversation's shape"
        /// The way up from the field didn't come to its window or page, or the field's role or subrole or a role on the
        /// way up got no answer in time: no rule is known to read by.
        case unanswered = "not told in time"
    }

    /// The roles of a field text is typed in: AppKit's text field and text view (a chat's composer, Messages' and
    /// WhatsApp's), a combo box, and what Chromium tells of an input and a multi-line text box (Slack's composer). An
    /// element of another role that tells a selected text range (`selectsText`: a content-editable) is one too.
    static let fieldRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox"]
    /// A field of a form (a mail's To and Subject): the walk counts them where it reads (`fields`). A text area is
    /// none of them: a chat may show its messages as text views one can select from.
    public static let formFieldRoles: Set<String> = ["AXTextField", "AXComboBox"]
    public static let searchSubrole = "AXSearchField"
    /// What holds the items of a list: a field in one is an item being edited (Finder's rename: a field in its cell, in
    /// its row of the file list), which scrolls with the others; a chat's composer stays put under its messages.
    static let listRoles: Set<String> = ["AXRow", "AXCell", "AXTable", "AXOutline", "AXList", "AXBrowser", "AXGrid"]
    /// How many pieces of text at the least, of two characters or more each, a conversation shows: messages with their
    /// times or senders. One or two are a label, a date over a note, a dialog's title and prompt.
    static let several = 3

    /// Whether the field is in a web page (its title is the page's), and whether it is in a toolbar outside one.
    public var inPage: Bool { above.last == "AXWebArea" }
    public var inToolbar: Bool { !inPage && above.contains("AXToolbar") }

    /// Whether the focused element is a field text is typed in (`fieldRoles`, `selectsText`); never a
    /// page itself (a web area tells a selected range, and what is before it are the browser's tabs).
    public var isTextField: Bool { role != "AXWebArea" && (role.map(Self.fieldRoles.contains) ?? false || selectsText) }

    /// Why the focused element has no conversation's messages, before anything above it is read; nil: it may have.
    /// Not where it is no text field (a file list: Finder's names were taken for messages), a search field, a toolbar's
    /// field, or outside a web page a field in an item of a list (a page's lists are its markup: as before there).
    public var fieldRefusal: Refusal? {
        if !isTextField { return .noTextField }
        if subrole == Self.searchSubrole { return .searchField }
        if inToolbar { return .toolbar }
        if !inPage, above.contains(where: { $0.map(Self.listRoles.contains) ?? false }) { return .listItem }
        return nil
    }

    /// Why what was read above the field isn't a conversation's messages; nil: it is used. In a web page what was read
    /// is used as before. Elsewhere a note's, a document's or a mail's editor is a text area as a composer is: what was
    /// read must look like a conversation's, `several` pieces with no form's field among them (a mail's labels sit
    /// beside its fields). Where it can't be told, nothing is used: the field starts as the app's last one.
    public var refusal: Refusal? {
        if let refusal = fieldRefusal { return refusal }
        guard !inPage else { return nil }
        let counted = pieces.filter { $0 >= 2 }.count
        return counted >= Self.several && fields == 0 ? nil : .notConversation
    }

    /// Whether the walk stops at `role` reading what is above the field: a splitter, past which is another pane of the
    /// window (a sidebar, a list of notes or files), never the field's own conversation.
    public static func endsPane(_ role: String?) -> Bool { role == "AXSplitter" }
}
