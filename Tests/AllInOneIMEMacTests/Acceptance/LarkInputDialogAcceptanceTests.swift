import AllInOneIMEMac
import ApplicationServices
import Testing

struct LarkInputDialogAcceptanceTests {
    static let inside = "Inside the input: Ivo Example"

    enum Holder: String, CaseIterable {
        case textField, textArea, comboBox, messageBox

        var role: String {
            switch self {
            case .textField: kAXTextFieldRole as String
            case .textArea, .messageBox: kAXTextAreaRole as String
            case .comboBox: kAXComboBoxRole as String
            }
        }
    }

    static let dialogs: [(role: String, subrole: String)] = [("AXDialog", ""), ("AXSheet", ""),
                                                             (kAXGroupRole as String, "AXApplicationDialog")]

    static func tree(_ holder: Holder, role: String, subrole: String = "") throws -> (tree: LarkWatchedTree, below: Set<Int>) {
        let frame = LarkLateDialogAcceptanceTests.elsewhere
        var nodes = LarkConversation.window(LarkParts.bare())
        let below = { (depth: Int) in
            [LarkNode(depth: depth + 1, role: kAXGroupRole as String, frame: frame),
             LarkNode(depth: depth + 2, role: role, subrole: subrole, value: inside, frame: frame)]
        }
        let input: Int
        if holder == .messageBox {
            input = try #require(nodes.firstIndex { $0.focused }, "premise: no message box")
            nodes.insert(contentsOf: below(nodes[input].depth), at: input + 1)
        } else {
            var parts = LarkParts.bare()
            parts.besidePage = [LarkNode(depth: 0, role: holder.role, frame: frame)] + below(0)
            nodes = LarkConversation.window(parts)
            input = try #require(nodes.firstIndex { $0.value == inside }, "premise: no input") - 2
        }
        let base = LarkTree(nodes)
        #expect(base.nodes[input].role == holder.role, "premise: the holder is \(base.nodes[input].role)")
        return (LarkWatchedTree(base: base), [input + 1, input + 2])
    }

    @Test(arguments: Holder.allCases, dialogs.indices)
    func aDialogBelowATextInputGivesNoConversationAndItsValueIsNeverAsked(holder: Holder, index: Int) throws {
        let (role, subrole) = Self.dialogs[index]
        let (tree, below) = try Self.tree(holder, role: role, subrole: subrole)
        let outcome = LarkPane.outcome(tree, focused: tree.focused)
        LarkPane.expectNothing(outcome, "role \(role), subrole '\(subrole)' below the \(holder)", because: LarkReason.dialog)
        #expect(below.isDisjoint(with: tree.calls.valueReads), "a value below the \(holder) was asked")
    }

    @Test(arguments: Holder.allCases, [kAXGroupRole as String, kAXStaticTextRole as String])
    func aTextInputWithPlainDescendantsStillGivesTheConversationWithoutItsText(holder: Holder, role: String) throws {
        let (tree, below) = try Self.tree(holder, role: role)
        LarkPane.expectTranscript(LarkPane.outcome(tree, focused: tree.focused), "a plain \(role) below the \(holder)")
        #expect(below.isDisjoint(with: tree.calls.valueReads), "a value below the \(holder) was asked")
    }
}
