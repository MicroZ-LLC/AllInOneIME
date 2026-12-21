import AllInOneIMECore
import AllInOneIMEMac
import Testing

struct LarkWebAreaTimeAcceptanceTests {
    static let messages = LarkConversation.messages
    static let notWhole = "the page could not be checked whole"
    static let slack = 5

    enum Page: String, CaseIterable, CustomTestStringConvertible {
        case plain, withSidebar, withRail
        var testDescription: String { rawValue }

        var body: [LarkNode] {
            switch self {
            case .plain: return LarkConversation.conversation(at: 11)
            case .withSidebar:
                return LarkConversation.chatList(.wrappedGroups, at: 11, frame: LarkGeometry.leftRail) + LarkConversation.conversation(at: 11)
            case .withRail:
                return [LarkConversation.group(at: 11)] + LarkConversation.chatList(.flatGroups, at: 12, frame: LarkGeometry.rightRail)
                    + LarkConversation.messageList(at: 12) + LarkConversation.composer(at: 11)
            }
        }
    }

    struct Outcome {
        var lines: [String]
        var source: FrontContext.Source?
        var refusal: String?
    }

    static func reason<Tree: AccessibilityTree>(of walk: ConversationWalk<Tree>) -> String? {
        let refusal = Mirror(reflecting: walk).descendant("webAreaRefusal", "some")
        return (refusal as? any RawRepresentable)?.rawValue as? String
    }

    static func read(_ tree: LarkWatchedTree) -> Outcome {
        var walk = ConversationWalk(tree: tree, characters: LarkPane.characters, elements: 6000)
        let source = walk.source(above: tree.focused)
        guard case let .conversation(_, rows, _)? = source else { return Outcome(lines: [], source: source, refusal: Self.reason(of: walk)) }
        let lines = rows.flatMap { $0.split(separator: "\n").map(String.init) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return Outcome(lines: lines, source: source, refusal: Self.reason(of: walk))
    }

    @Test(arguments: Page.allCases)
    func whereverTheTimeRunsOutAReadGivesTheWholeConversationOrNothingForTheOneReasonThePageCouldNotBeCheckedWhole(page: Page) {
        let tree = LarkTree(LarkConversation.window(around: page.body))
        let control = Self.read(LarkWatchedTree(base: tree))
        #expect(control.lines == Self.messages && control.refusal == nil, "control: the tree within its time gave \(control.lines), \(control.refusal ?? "no refusal")")
        let watched = LarkWatchedTree(base: tree)
        _ = Self.read(watched)
        let needed = watched.calls.count
        #expect(needed > 20, "premise: a complete read made only \(needed) reads")
        var gaveNothing = 0
        for point in 1...(needed + Self.slack) {
            let outcome = Self.read(LarkWatchedTree(base: tree, timeUpAfter: point))
            if outcome.lines == Self.messages && outcome.refusal == nil { continue }
            gaveNothing += 1
            #expect(outcome.lines.isEmpty && outcome.source == nil, "time up after \(point) of \(needed) reads: text was taken: \(outcome.lines)")
            #expect(outcome.refusal == Self.notWhole, "time up after \(point) of \(needed) reads: the reason was \(outcome.refusal ?? "none")")
        }
        #expect(gaveNothing > 0, "premise: no time-up point cut the read short")
    }
}
