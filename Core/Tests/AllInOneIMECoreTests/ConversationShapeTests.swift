import Testing
@testable import AllInOneIMECore

/// Whether what the shell read above the focused element is taken for a conversation's messages (`ConversationShape`):
/// only in a field text is typed in, never in a search field, an item edited in a list or a toolbar's field, and outside a
/// web page only where what was read looks like a conversation. The roles are those macOS tells (an AppKit window
/// built and asked in-process: `NSTextView` is an AXTextArea in an AXScrollArea; a view-based table's or outline's
/// field an AXTextField in an AXCell in an AXRow; `NSSplitView` an AXSplitGroup of its panes and AXSplitters).
struct ConversationShapeTests {
    /// A chat's composer outside a web page (Messages', WhatsApp's: a text view in its scroll area, under the messages,
    /// in the window's right pane) and what is read above it: times, messages, a sender's name.
    static let chatAbove: [String?] = ["AXScrollArea", "AXGroup", "AXSplitGroup"]
    static let chatPieces = [9, 24, 41, 13, 6]

    @Test func aChatsComposerHasItsMessagesRead() {
        let composer = ConversationShape(role: "AXTextArea", above: Self.chatAbove, pieces: Self.chatPieces)
        #expect(composer.fieldRefusal == nil)
        #expect(composer.refusal == nil)
        // A one-line field, a combo box, and an element of another role that tells a selected text range: a text field
        // all the same.
        for role in ["AXTextField", "AXComboBox"] {
            #expect(ConversationShape(role: role, above: Self.chatAbove, pieces: Self.chatPieces).refusal == nil, "\(role)")
        }
        #expect(ConversationShape(role: "AXGroup", selectsText: true, above: Self.chatAbove, pieces: Self.chatPieces).refusal == nil)
    }

    @Test func aWebPagesComposerHasWhatIsAboveItReadAsBefore() {
        // Slack's composer: a content-editable with role textbox, multi-line (Chromium tells an AXTextArea with a
        // selected text range); one piece of text above it in the page is used as before.
        let slack = ConversationShape(role: "AXTextArea", selectsText: true, above: ["AXGroup", "AXGroup", "AXWebArea"], pieces: [30])
        #expect(slack.inPage && slack.refusal == nil)
        // A content-editable of no text role, by its selected text range.
        #expect(ConversationShape(role: "AXGroup", selectsText: true, above: ["AXWebArea"], pieces: [30]).refusal == nil)
    }

    /// Finder with its file list focused: file and folder names were taken for 161 characters of messages and switched the
    /// field's language to English (seen on a real Mac). The list is no field text is typed in.
    @Test func aFileListIsNoFieldSoNothingAboveItIsAConversation() {
        let finder = ConversationShape(role: "AXOutline", above: ["AXScrollArea", "AXSplitGroup"], pieces: [12, 9, 30, 17, 25, 8, 21, 14, 25])
        #expect(finder.fieldRefusal == .noTextField)
        // A page itself, focused, tells a selected text range: no field all the same (before it are the browser's tabs).
        #expect(ConversationShape(role: "AXWebArea", selectsText: true, above: ["AXScrollArea", "AXGroup"]).fieldRefusal == .noTextField)
        #expect(finder.refusal == .noTextField)
        for role in ["AXList", "AXTable", "AXGroup", "AXWebArea", "AXButton", "AXStaticText"] {
            #expect(ConversationShape(role: role, above: Self.chatAbove, pieces: Self.chatPieces).fieldRefusal == .noTextField, "\(role)")
        }
        #expect(ConversationShape(role: nil, above: Self.chatAbove, pieces: Self.chatPieces).fieldRefusal == .noTextField)
        // A page with no field focused (a link, the page itself) is no conversation's field either.
        #expect(ConversationShape(role: "AXLink", above: ["AXGroup", "AXWebArea"], pieces: [30, 40, 50]).refusal == .noTextField)
    }

    @Test func aSearchFieldIsNoConversation() {
        let search = ConversationShape(role: "AXTextField", subrole: "AXSearchField", above: Self.chatAbove, pieces: Self.chatPieces)
        #expect(search.fieldRefusal == .searchField)
        #expect(search.refusal == .searchField)
        // In a web page too (an input of type search).
        let page = ConversationShape(role: "AXTextField", subrole: "AXSearchField", above: ["AXGroup", "AXWebArea"], pieces: [30, 40])
        #expect(page.refusal == .searchField)
    }

    /// Finder's rename: the name's field in its cell, in its row of the file list (an outline in list view, a table, a
    /// browser's list in column view, a list in icon view).
    @Test func aFieldInAnItemOfAListIsNoConversation() {
        let rename = ConversationShape(role: "AXTextField", above: ["AXCell", "AXRow", "AXOutline", "AXScrollArea", "AXSplitGroup"],
                                       pieces: [12, 9, 30, 17])
        #expect(rename.fieldRefusal == .listItem)
        #expect(rename.refusal == .listItem)
        for item in [["AXRow", "AXTable"], ["AXList", "AXScrollArea", "AXBrowser"], ["AXGroup", "AXList", "AXScrollArea"], ["AXCell", "AXGrid"]] {
            #expect(ConversationShape(role: "AXTextField", above: item + ["AXSplitGroup"], pieces: Self.chatPieces).fieldRefusal == .listItem, "\(item)")
        }
        // A web page's lists are the page's markup, not an item being edited: as before there.
        let page = ConversationShape(role: "AXTextArea", above: ["AXGroup", "AXList", "AXGroup", "AXWebArea"], pieces: [30])
        #expect(page.refusal == nil)
    }

    @Test func aToolbarsFieldIsNoConversationAsBefore() {
        let address = ConversationShape(role: "AXTextField", above: ["AXGroup", "AXToolbar"], pieces: [30, 40, 50])
        #expect(address.inToolbar && address.refusal == .toolbar)
        // A page in a toolbar's popover is still the page.
        #expect(!ConversationShape(role: "AXTextArea", above: ["AXGroup", "AXToolbar", "AXWebArea"]).inToolbar)
    }

    /// A note's, a document's or a mail's editor: a text area all the same, so what was read above it must look like a
    /// conversation: several pieces of text (a chat shows messages with their times or senders), none of them a form's
    /// labels beside its fields.
    @Test func outsideAPageWhatWasReadMustLookLikeAConversation() {
        func shape(_ pieces: [Int], fields: Int = 0) -> ConversationShape {
            ConversationShape(role: "AXTextArea", above: Self.chatAbove, pieces: pieces, fields: fields)
        }
        #expect(shape([9, 24, 41]).refusal == nil)
        // Nothing, one or two pieces: a label, a date over a note, a dialog's title and prompt.
        #expect(shape([]).refusal == .notConversation)
        #expect(shape([22]).refusal == .notConversation)
        #expect(shape([5, 80]).refusal == .notConversation)
        // A mail's header: its labels (To:, Cc:, Subject:) beside its fields.
        #expect(shape([8, 3, 3], fields: 3).refusal == .notConversation)
        #expect(shape([9, 24, 41, 13], fields: 1).refusal == .notConversation)
        // A character alone (a count on a badge, a mark) is no piece of a conversation.
        #expect(shape([1, 1, 1, 30]).refusal == .notConversation)
        #expect(shape([2, 2, 3]).refusal == nil, "short messages: 好的, 收到, 明天见")
    }

    @Test func onlyAFieldsOwnPaneIsReadPastNoSplitter() {
        #expect(ConversationShape.endsPane("AXSplitter"))
        #expect(!ConversationShape.endsPane("AXScrollArea") && !ConversationShape.endsPane(nil))
    }
}
