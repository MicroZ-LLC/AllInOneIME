import AllInOneIMEMac
import ApplicationServices
import Testing

struct LarkMarkedAncestorAcceptanceTests {
    static let markedRoles = ["AXLandmarkSearch", "AXSearchField", "AXDialog", "AXAlert", "AXStatus", "AXTooltip",
                              "AXLandmarkNavigation"]

    static func treeWithAncestor(role: String) -> LarkTree {
        let tree = LarkTree.bare()
        var nodes = tree.nodes
        nodes[tree.ancestors(of: tree.focused)[2]].role = role
        return LarkTree(nodes)
    }

    @Test(arguments: markedRoles)
    func aMessageBoxUnderAnAncestorMarkedByItsRoleAloneGivesNoConversation(role: String) {
        let tree = Self.treeWithAncestor(role: role)
        let outcome = LarkPane.outcome(tree, focused: tree.focused)
        LarkPane.expectNothing(outcome, "an ancestor with role \(role) and no subrole", because: LarkReason.leftOut)
    }

    @Test func aMessageBoxUnderAnOrdinaryGroupStillGivesTheConversation() {
        let tree = Self.treeWithAncestor(role: kAXGroupRole as String)
        LarkPane.expectTranscript(LarkPane.outcome(tree, focused: tree.focused), "every ancestor is an ordinary group")
    }

    @Test(arguments: markedRoles)
    func theComposerRulesRefuseARoleThatMarksAnotherPartWithNoSubrole(role: String) {
        #expect(ConversationComposerRules.refuses(role: role, subrole: nil), "\(role) with no subrole is not refused")
    }

    @Test(arguments: [nil, "AXLandmarkMain", "AXLandmarkRegion"] as [String?])
    func theComposerRulesDoNotRefuseAGroupThatIsUnmarkedOrTheMainLandmarkOrARegion(subrole: String?) {
        #expect(!ConversationComposerRules.refuses(role: kAXGroupRole as String, subrole: subrole), "AXGroup with subrole \(subrole ?? "nil") is refused")
    }
}
