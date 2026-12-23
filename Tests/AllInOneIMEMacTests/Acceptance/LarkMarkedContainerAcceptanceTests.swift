import ApplicationServices
import CoreGraphics
import Testing

struct LarkMarkedContainerAcceptanceTests {
    static let marked = ["Marked: first row of another part", "Marked: second row of another part"]

    static let markedSubroles = ["AXLandmarkSearch", "AXDialog", "AXLandmarkRegion", "AXSystemDialog", "AXLandmarkForm",
                                 "AXLandmarkContentInfo", "AXLandmarkNavigation", "AXLandmarkComplementary", "AXLandmarkBanner",
                                 "AXApplicationAlert", "AXApplicationStatus", "AXUserInterfaceTooltip", "AXSearchField"]
    static let markedRoles = ["AXLandmarkSearch", "AXLandmarkRegion", "AXDialog", "AXAlert", "AXStatus", "AXTooltip"]

    static func absentList(role: String = kAXGroupRole as String, subrole: String = "") -> LarkParts {
        var parts = LarkParts.bare()
        parts.list = false
        let container = LarkNode(depth: 0, role: role, subrole: subrole, frame: LarkReal.list)
        parts.besideList = [container] + LarkReal.lines(marked, from: 0).flatMap {
            [LarkConversation.group(at: 1, frame: $0.frame), LarkConversation.text($0.text, at: 2, frame: $0.frame)]
        }
        return parts
    }

    static func expectNeverTaken(_ parts: LarkParts, _ mark: String, because reason: String) {
        LarkPane.expectTranscript(LarkPane.outcome(absentList()), "control: the same container without a mark", marked)
        LarkPane.expectNothing(LarkPane.outcome(parts), "a container marked \(mark) with the list absent", because: reason)
    }

    @Test(arguments: markedSubroles)
    func aContainerWhoseOwnSubroleMarksAnotherPartIsNeverTakenWhenTheListIsAbsent(subrole: String) {
        let reason = ["AXDialog", "AXSystemDialog"].contains(subrole) ? LarkReason.dialog : LarkReason.noList
        Self.expectNeverTaken(Self.absentList(subrole: subrole), "subrole \(subrole)", because: reason)
    }

    @Test(arguments: markedRoles)
    func aContainerWhoseOwnRoleMarksAnotherPartIsNeverTakenWhenTheListIsAbsent(role: String) {
        let reason = role == "AXDialog" ? LarkReason.dialog : LarkReason.noList
        Self.expectNeverTaken(Self.absentList(role: role), "role \(role)", because: reason)
    }

    @Test(arguments: ["", "AXApplicationLog", "AXLandmarkMain"])
    func aListThatIsUnmarkedOrALogOrTheMainLandmarkIsStillTaken(subrole: String) {
        var parts = LarkParts.bare()
        parts.listSubrole = subrole
        LarkPane.expectTranscript(LarkPane.outcome(parts), "a list with subrole '\(subrole)'")
    }
}
