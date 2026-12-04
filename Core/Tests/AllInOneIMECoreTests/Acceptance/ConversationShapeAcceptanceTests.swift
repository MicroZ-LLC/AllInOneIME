import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for "auto language reads the messages above the field only in a conversation" (0.7.7,
// conversation-only), written from the specification's text only:
//
// 1. A focused element that is no field text is typed in (a file list, a link, a group, no role at all) and tells no
//    selected text range: refused, the reason "no text field".
// 2. A field: a text field, a text area or a combo box; or an element of any other role that tells a selected text range.
// 3. A search field is refused, in a web page too.
// 4. A field in a toolbar outside a web page is refused.
// 5. Outside a web page, a field with a row, cell, table, outline, list, browser or grid above it (an item being renamed
//    in a list) is refused. In a web page (the outermost element above is its web area) this doesn't apply.
// 6. Outside a web page, what was read is used only if it has at least 3 pieces of 2 characters or more and no form
//    field (a text field, a combo box) was passed among them. One-character pieces don't count.
// 7. In a web page, once the field passes, what was read is used whatever its shape (even one piece).
// 8. Reading stops at a splitter; no other role ends the pane.
// 9. Real scenes, one test each.
//
// The shell walks up from the focused element with Accessibility and tells the core what it found
// (`ConversationShape`): roles, counts and lengths, never the text. That walk can't run here: these tests give the core
// the shapes a real app's window would give. Which roles a real app tells (Finder's, Mail's, Slack's) is the shell's
// part, which only a scripted run on a real Mac shows.
//
// The last suite drives a text field's session with the rig of AutoLanguageAcceptanceTests (AutoLanguageRig.swift): a
// read the shell refused comes with no messages and no chat's name.

private typealias Shape = ConversationShape

private extension FakeHost {
    var language: Language { composer.inputLanguage }
}

/// Above a composer in a native window, nearest first, up to the window (not it).
private let nativePane: [String?] = ["AXScrollArea", "AXGroup", "AXSplitGroup"]
/// Above a field in a web page, nearest first, up to the page's web area.
private let pagePane: [String?] = ["AXGroup", "AXGroup", "AXWebArea"]
/// What was read above a chat's composer: five messages' lengths.
private let fiveMessages = [24, 18, 31, 9, 27]
/// The roles of what holds a list's items (5).
private let listRoles = ["AXRow", "AXCell", "AXTable", "AXOutline", "AXList", "AXBrowser", "AXGrid"]

@Suite("Auto language: the messages above the field, only in a conversation (ConversationShape)")
struct ConversationShapeAcceptanceTests {
    /// What was read above a field (lengths of its pieces, form fields passed among them) and whether it is used.
    struct Read: Sendable, CustomTestStringConvertible {
        var pieces: [Int]
        var fields = 0
        var used: Bool
        var testDescription: String
    }

    // MARK: 1 — no text field

    @Test(arguments: ["AXOutline", "AXLink", "AXGroup", nil, "AXList", "AXTable", "AXButton", "AXStaticText"] as [String?])
    func anElementNoTextIsTypedInIsRefusedAsNoTextField(_ role: String?) {
        for above in [nativePane, pagePane] {
            let shape = Shape(role: role, selectsText: false, above: above, pieces: fiveMessages)
            #expect(!shape.isTextField, "\(above)")
            #expect(shape.fieldRefusal?.rawValue == "no text field", "\(above)")
            #expect(shape.refusal?.rawValue == "no text field", "\(above)")
        }
    }

    // MARK: 2 — what a field is

    @Test(arguments: ["AXTextField", "AXTextArea", "AXComboBox"])
    func aTextFieldATextAreaAndAComboBoxAreFields(_ role: String) {
        for selectsText in [false, true] {
            let shape = Shape(role: role, selectsText: selectsText, above: nativePane, pieces: fiveMessages)
            #expect(shape.isTextField, "selectsText: \(selectsText)")
            #expect(shape.fieldRefusal == nil, "selectsText: \(selectsText)")
            #expect(shape.refusal == nil, "selectsText: \(selectsText)")
        }
    }

    /// A content-editable and the like: no field's role, but a selected text range.
    @Test(arguments: ["AXGroup", "AXScrollArea", "AXStaticText", "AXLink", nil] as [String?])
    func anyOtherRoleThatTellsASelectedTextRangeIsAField(_ role: String?) {
        let shape = Shape(role: role, selectsText: true, above: nativePane, pieces: fiveMessages)
        #expect(shape.isTextField)
        #expect(shape.fieldRefusal == nil)
        #expect(shape.refusal == nil)
        let without = Shape(role: role, selectsText: false, above: nativePane, pieces: fiveMessages)
        #expect(without.refusal?.rawValue == "no text field", "the same element telling no selected text range")
    }

    // MARK: 2a — a web page itself

    /// A focused page tells a selected text range (what is selected in it to read), but no text is typed in it.
    @Test func aWebPageItselfIsNeverAFieldEvenWhereItTellsASelectedTextRange() {
        for selectsText in [true, false] {
            for above in [nativePane, ["AXScrollArea", "AXGroup"], [] as [String?]] {
                let page = Shape(role: "AXWebArea", selectsText: selectsText, above: above, pieces: fiveMessages)
                #expect(!page.isTextField, "selectsText: \(selectsText) \(above)")
                #expect(page.fieldRefusal == Shape.Refusal.noTextField, "selectsText: \(selectsText) \(above)")
                #expect(page.refusal == Shape.Refusal.noTextField, "selectsText: \(selectsText) \(above)")
                #expect(page.refusal?.rawValue == "no text field", "selectsText: \(selectsText) \(above)")
            }
        }
    }

    // MARK: 3 — a search field

    @Test(arguments: ["AXTextField", "AXComboBox", "AXTextArea"])
    func aSearchFieldIsRefusedInAWebPageToo(_ role: String) {
        for above in [nativePane, pagePane, [] as [String?]] {
            let shape = Shape(role: role, subrole: "AXSearchField", above: above, pieces: fiveMessages)
            #expect(shape.isTextField, "a search field is a field (2): \(above)")
            #expect(shape.fieldRefusal != nil, "\(above)")
            #expect(shape.refusal != nil, "\(above)")
            #expect(shape.refusal?.rawValue != "no text field", "\(above)")
        }
    }

    // MARK: 4 — a toolbar's field

    @Test func aFieldInAToolbarOutsideAWebPageIsRefused() {
        for above: [String?] in [["AXToolbar"], ["AXGroup", "AXToolbar"], ["AXGroup", "AXToolbar", "AXGroup"]] {
            for role in ["AXTextField", "AXComboBox"] {
                let shape = Shape(role: role, above: above, pieces: fiveMessages)
                #expect(!shape.inPage, "\(above)")
                #expect(shape.inToolbar, "\(role) \(above)")
                #expect(shape.fieldRefusal != nil, "\(role) \(above)")
                #expect(shape.refusal != nil, "\(role) \(above)")
            }
        }
    }

    /// A toolbar in a page's markup is the page's: only a field in a toolbar outside a web page is refused (4, 7).
    @Test func aToolbarInsideAWebPageDoesNotRefuseItsField() {
        let shape = Shape(role: "AXTextArea", selectsText: true, above: ["AXGroup", "AXToolbar", "AXGroup", "AXWebArea"],
                          pieces: [30])
        #expect(shape.inPage)
        #expect(!shape.inToolbar)
        #expect(shape.fieldRefusal == nil)
        #expect(shape.refusal == nil)
    }

    // MARK: 5 — an item of a list being edited

    @Test(arguments: listRoles)
    func outsideAWebPageAFieldWithAListsRoleAboveItIsRefused(_ list: String) {
        let aboves: [[String?]] = [[list, "AXScrollArea", "AXSplitGroup"], ["AXGroup", list, "AXScrollArea"],
                                   ["AXGroup", "AXGroup", "AXScrollArea", list]]
        for above in aboves {
            for role in ["AXTextField", "AXTextArea"] {
                let shape = Shape(role: role, selectsText: true, above: above, pieces: fiveMessages)
                #expect(!shape.inPage, "\(above)")
                #expect(shape.fieldRefusal != nil, "\(role) \(above)")
                #expect(shape.refusal != nil, "\(role) \(above)")
                #expect(shape.refusal?.rawValue != "no text field", "\(role) \(above)")
            }
        }
    }

    @Test(arguments: listRoles)
    func inAWebPageAListsRoleAboveTheFieldDoesNotRefuseIt(_ list: String) {
        for above: [String?] in [[list, "AXGroup", "AXWebArea"], ["AXGroup", list, "AXWebArea"]] {
            let shape = Shape(role: "AXTextArea", selectsText: true, above: above, pieces: [12])
            #expect(shape.inPage, "\(above)")
            #expect(shape.fieldRefusal == nil, "\(above)")
            #expect(shape.refusal == nil, "\(above)")
        }
    }

    @Test func aWebPageIsWhereTheOutermostElementAboveIsItsWebArea() {
        #expect(Shape(role: "AXTextArea", above: ["AXWebArea"]).inPage)
        #expect(Shape(role: "AXTextArea", above: pagePane).inPage)
        #expect(!Shape(role: "AXTextArea", above: []).inPage, "nothing above")
        #expect(!Shape(role: "AXTextArea", above: nativePane).inPage, "a native window")
        #expect(!Shape(role: "AXTextArea", above: ["AXWebArea", "AXScrollArea", "AXSplitGroup"]).inPage,
                "a web area above, but not the outermost element")
    }

    // MARK: 6 — what was read outside a web page

    static let readOutsideAPage = [
        Read(pieces: [2, 2, 2], used: true, testDescription: "three pieces of two characters"),
        Read(pieces: fiveMessages, used: true, testDescription: "five messages"),
        Read(pieces: [24, 1, 18, 1, 1, 31], used: true, testDescription: "three messages among one-character pieces"),
        Read(pieces: [24, 18], used: false, testDescription: "two pieces"),
        Read(pieces: [24, 18, 1], used: false, testDescription: "two pieces and a one-character one"),
        Read(pieces: [2, 2, 1, 1, 1, 1, 1], used: false, testDescription: "two pieces among many one-character ones"),
        Read(pieces: [1, 1, 1, 1, 1, 1], used: false, testDescription: "one-character pieces only"),
        Read(pieces: [24, 18, 0], used: false, testDescription: "two pieces and an empty one"),
        Read(pieces: [], used: false, testDescription: "nothing read"),
        Read(pieces: [24, 18, 31], fields: 1, used: false, testDescription: "three pieces, a form field among them"),
        Read(pieces: fiveMessages, fields: 2, used: false, testDescription: "five pieces, two form fields among them"),
    ]

    @Test(arguments: readOutsideAPage)
    func outsideAWebPageWhatWasReadIsUsedOnlyInAConversationsShape(_ read: Read) {
        for role in ["AXTextArea", "AXTextField"] {
            let shape = Shape(role: role, selectsText: true, above: nativePane, pieces: read.pieces, fields: read.fields)
            #expect(shape.fieldRefusal == nil, "the field itself passes: \(role)")
            #expect((shape.refusal == nil) == read.used, "\(role): \(String(describing: shape.refusal))")
            if !read.used { #expect(shape.refusal?.rawValue != "no text field", "\(role)") }
        }
    }

    // MARK: 7 — what was read in a web page

    static let readInAPage = [
        Read(pieces: [40], used: true, testDescription: "one piece"),
        Read(pieces: [1], used: true, testDescription: "one one-character piece"),
        Read(pieces: [24, 18], used: true, testDescription: "two pieces"),
        Read(pieces: [1, 1, 1, 1], used: true, testDescription: "one-character pieces only"),
        Read(pieces: [3, 22, 8, 18], fields: 2, used: true, testDescription: "a form's fields passed among them"),
    ]

    @Test(arguments: readInAPage)
    func inAWebPageWhatWasReadIsUsedWhateverItsShape(_ read: Read) {
        for role in ["AXTextArea", "AXTextField", "AXGroup"] {
            let shape = Shape(role: role, selectsText: true, above: pagePane, pieces: read.pieces, fields: read.fields)
            #expect(shape.inPage)
            #expect(shape.fieldRefusal == nil, "\(role)")
            #expect(shape.refusal == nil, "\(role): \(String(describing: shape.refusal))")
        }
    }

    // MARK: 8 — the pane ends at a splitter

    @Test func readingStopsAtASplitter() {
        #expect(Shape.endsPane("AXSplitter"))
    }

    @Test(arguments: ["AXSplitGroup", "AXScrollArea", "AXGroup", "AXWindow", "AXSheet", "AXToolbar", "AXWebArea",
                      "AXList", "AXRow", "AXOutline", "AXTabGroup", "AXLayoutArea", "AXStaticText", "AXTextField", "",
                      nil] as [String?])
    func noOtherRoleEndsThePane(_ role: String?) {
        #expect(!Shape.endsPane(role))
    }

    // MARK: 9 — scenes

    /// Finder's list view has the focus, file names all around it: not a field, so the names aren't messages.
    @Test func finderWithItsFileListFocused() {
        let finder = Shape(role: "AXOutline", above: ["AXScrollArea", "AXSplitGroup"], pieces: [14, 9, 22, 17, 11, 8])
        #expect(!finder.isTextField)
        #expect(finder.fieldRefusal?.rawValue == "no text field")
        #expect(finder.refusal?.rawValue == "no text field")
    }

    /// A file being renamed in Finder's list: a text field in its cell, in its row of the list.
    @Test func finderRenamingAFile() {
        let rename = Shape(role: "AXTextField", selectsText: true,
                           above: ["AXCell", "AXRow", "AXOutline", "AXScrollArea", "AXSplitGroup"],
                           pieces: [14, 9, 22, 17, 11])
        #expect(rename.isTextField)
        #expect(!rename.inPage)
        #expect(rename.fieldRefusal != nil, "refused before anything is read")
        #expect(rename.refusal != nil)
    }

    /// A notes app's editor: the date over the note is all that is read; the list of notes is past a splitter.
    @Test func aNotesEditorWithADateLineAbove() {
        #expect(Shape.endsPane("AXSplitter"), "the list of notes, past the splitter, isn't read")
        let note = Shape(role: "AXTextArea", selectsText: true, above: ["AXScrollArea", "AXGroup", "AXSplitGroup"],
                         pieces: [24])
        #expect(note.fieldRefusal == nil, "a text area: the field passes")
        #expect(note.refusal != nil, "a date line is no conversation")
    }

    /// A mail's body being written: above it the labels To, Cc, Subject and what is in their fields (two text fields).
    @Test func aMailComposeBodyWithToAndSubjectFieldsAbove() {
        let mail = Shape(role: "AXTextArea", selectsText: true, above: ["AXScrollArea", "AXGroup", "AXSplitGroup"],
                         pieces: [3, 22, 3, 8, 18], fields: 2)
        #expect(mail.fieldRefusal == nil, "a text area: the field passes")
        #expect(mail.refusal != nil, "a form's fields were passed")
    }

    /// A native chat app's composer, a text area under the chat's last five messages.
    @Test func aNativeChatComposerWithFiveMessagesAbove() {
        let chat = Shape(role: "AXTextArea", selectsText: true, above: ["AXScrollArea", "AXGroup", "AXSplitGroup"],
                         pieces: fiveMessages)
        #expect(chat.isTextField)
        #expect(!chat.inPage)
        #expect(!chat.inToolbar)
        #expect(chat.fieldRefusal == nil)
        #expect(chat.refusal == nil, "the messages are used")
    }

    /// A Slack-like app's composer in a web page (Chromium's multi-line text box), whatever the read above it gave.
    @Test func aSlackLikeComposerInAWebPage() {
        let above: [String?] = ["AXGroup", "AXGroup", "AXGroup", "AXGroup", "AXWebArea"]
        for pieces in [[42, 7, 35, 7, 19], [180]] {
            let slack = Shape(role: "AXTextArea", selectsText: true, above: above, pieces: pieces)
            #expect(slack.inPage)
            #expect(!slack.inToolbar)
            #expect(slack.fieldRefusal == nil, "\(pieces)")
            #expect(slack.refusal == nil, "the messages are used: \(pieces)")
        }
    }

    /// A browser's address bar: a text field in the window's toolbar, outside the page.
    @Test func aBrowsersAddressBar() {
        let bar = Shape(role: "AXTextField", selectsText: true, above: ["AXGroup", "AXToolbar"], pieces: [])
        #expect(bar.isTextField)
        #expect(!bar.inPage)
        #expect(bar.inToolbar)
        #expect(bar.fieldRefusal != nil, "refused before anything is read")
        #expect(bar.refusal != nil)
    }

    /// A dialog asking for a name: its title and one line of prompt above the field.
    @Test func aDialogWithATitleAndOnePrompt() {
        let dialog = Shape(role: "AXTextField", selectsText: true, above: ["AXGroup"], pieces: [16, 52])
        #expect(dialog.fieldRefusal == nil, "a text field: the field passes")
        #expect(dialog.refusal != nil, "a title and a prompt are no conversation")
    }
}

// MARK: - A text field's session

@Suite("Auto language: a read the shell refused")
struct ConversationRefusedReadAcceptanceTests {
    /// The shell refused what was above the field (its shape was no conversation's): it answers with no messages and no
    /// chat's name, under a native window's title. The field stays in the language the app's fields start in now, here
    /// the one it learned last (corrected to it with Shift before typing, twice in a row).
    @Test func aRefusedReadLeavesTheFieldInTheAppsLastLanguage() {
        let rig = AutoLanguageRig(start: .english)
        for _ in 0..<2 {
            let field = rig.field(app: AutoLanguageApps.messenger)
            rig.answer(field, title: "Messenger", name: nil, messages: nil)
            rig.shiftTap(field)
            field.type("nihao ")
            #expect(field.language == .chinese)
        }
        let field = rig.field(app: AutoLanguageApps.messenger)
        #expect(field.language == .chinese, "the app's last language")
        #expect(rig.answer(field, title: "Messenger", name: nil, messages: nil), "no read of the conversation was asked")
        #expect(field.language == .chinese, "the refused read changed the field's language")
        rig.passTime(field)
        #expect(field.language == .chinese, "something changed it later")
        // The same read with English messages (not refused) does change it: the refusal is what kept it.
        let read = rig.field(app: AutoLanguageApps.messenger)
        #expect(rig.answer(read, title: "Messenger", name: nil, messages: AutoLanguageMessages.english))
        #expect(read.language == .english)
    }
}
