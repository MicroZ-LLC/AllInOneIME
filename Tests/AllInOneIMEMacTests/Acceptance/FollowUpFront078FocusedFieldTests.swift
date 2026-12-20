import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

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
