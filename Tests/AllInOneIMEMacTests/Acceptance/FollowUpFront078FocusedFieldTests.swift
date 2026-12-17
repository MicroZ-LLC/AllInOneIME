import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

// Follow-up of the front context review, 0.7.8 (owner decisions, 2026-12-15), item F3, written from the finding's text
// by a separate agent (AGENTS.md rules 11 and 20). The bug: in Chrome, a content-editable editor exposed as an AXGroup
// (not one of `PageNode.fieldRoles`) with a selected text range is never taken as the focused field while Chrome's tree
// is woken (`FrontContextReader.builtFocus`), so such editors can't be read. Wanted: taken as the field when it is
// editable (it tells `AXEditableAncestor`, a settable `AXValue`, or an `AXSelectedTextRange`) and not secure. The pure
// predicate the reader decides by: `FrontWindowNodes.isFocusedField(role:subrole:editable:)`:
//  - an AXGroup, editable: the field; not editable: not;
//  - a field's role (`PageNode.fieldRoles`): the field, whether it tells it is edited or not;
//  - a web area, editable or not: no field (a web area tells a selected range: it is the page, not the field);
//  - no role: no field;
//  - a password field (subrole `AXSecureTextField`, or the role some apps give it) is still taken: its password check
//    then refuses it, rather than a wait for another field.
// And the reader (in the executable, its source read as FollowUpFront078SourceOrderTests reads it): `builtFocus` decides
// by `isFocusedField(`, telling it whether the element is edited from "AXEditableAncestor",
// `AXUIElementIsAttributeSettable` and `kAXSelectedTextRangeAttribute` (in its body, or in a function it calls, two
// calls deep, among the files that read Accessibility for it).

struct FollowUpFront078FocusedFieldTests {
    typealias Source = FollowUpFront078Source

    @Test func anEditableGroupIsTheField() {
        #expect(FrontWindowNodes.isFocusedField(role: "AXGroup", subrole: nil, editable: true))
    }

    @Test func aGroupThatIsntEditedIsNoField() {
        #expect(!FrontWindowNodes.isFocusedField(role: "AXGroup", subrole: nil, editable: false))
    }

    @Test(arguments: PageNode.fieldRoles.sorted(), [false, true])
    func aFieldsRoleIsTheFieldWhateverItTells(role: String, editable: Bool) {
        #expect(FrontWindowNodes.isFocusedField(role: role, subrole: nil, editable: editable))
    }

    @Test(arguments: [false, true])
    func aWebAreaIsNoField(editable: Bool) {
        #expect(!FrontWindowNodes.isFocusedField(role: "AXWebArea", subrole: nil, editable: editable))
    }

    @Test(arguments: [false, true])
    func noRoleIsNoField(editable: Bool) {
        #expect(!FrontWindowNodes.isFocusedField(role: nil, subrole: nil, editable: editable))
    }

    @Test(arguments: [false, true])
    func aPasswordFieldIsStillTaken(editable: Bool) {
        #expect(FrontWindowNodes.isFocusedField(role: kAXTextFieldRole, subrole: kAXSecureTextFieldSubrole, editable: editable))
        #expect(FrontWindowNodes.isFocusedField(role: kAXSecureTextFieldSubrole, subrole: nil, editable: editable))
    }

    /// `builtFocus` decides by the predicate, and reads what tells an element is edited.
    @Test func builtFocusDecidesByTheEditableField() throws {
        let file = "\(Source.executable)/FrontContextReader.swift"
        let reader = try Source.functions(in: file)
        let built = try #require(reader.first { $0.name == "builtFocus" }, "no builtFocus")
        let call = try #require(built.body.range(of: #"isFocusedField\([^)]*\)"#, options: .regularExpression),
                                "builtFocus doesn't decide by isFocusedField: \(built.body)")
        let arguments = built.body[call]
        #expect(!arguments.contains("editable: false") && !arguments.contains("editable: true"),
                "whether it is edited isn't told: \(arguments)")
        let homes = ["FrontContextReader", "ConversationReader", "PageContextReader", "FocusedField", "AXTree", "SelectedText"]
            .map { "\(Source.executable)/\($0).swift" }
        let extra = try Source.executableFiles(containing: "AXEditableAncestor")
        var among: [Source.Function] = []
        for path in Set(homes + extra).sorted() { among += try Source.functions(in: path) }
        let reached = Source.reached(from: built, among: among, depth: 2).map(\.body).joined(separator: "\n")
        for needle in ["AXEditableAncestor", "AXUIElementIsAttributeSettable", "kAXSelectedTextRangeAttribute"] {
            #expect(reached.contains(needle), "builtFocus never reads \(needle)")
        }
    }
}
