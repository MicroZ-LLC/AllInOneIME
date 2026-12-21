import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

@Suite(.serialized)
struct ChatLegacyWalkAcceptanceTests {
    static let result = "Search result: Hana Example"

    enum Part: String, CaseIterable, CustomTestStringConvertible {
        case searchLandmark, secureRole
        var testDescription: String { rawValue }

        func nodes(role: String? = nil) -> [LarkNode] {
            let holder: LarkNode
            switch self {
            case .searchLandmark: holder = LarkNode(depth: 4, role: role ?? kAXGroupRole as String, subrole: role == nil ? "AXLandmarkSearch" : "")
            case .secureRole: holder = LarkNode(depth: 4, role: role ?? "AXSecureTextField")
            }
            return [holder, LarkConversation.text(ChatLegacyWalkAcceptanceTests.result, at: 5)]
        }
    }

    static func teams(_ extra: [LarkNode]) -> [LarkNode] {
        var nodes = LarkConversation.webViewHost()
        nodes.insert(contentsOf: extra, at: nodes.count - 2)
        return nodes
    }

    static func lines(_ nodes: [LarkNode]) throws -> String {
        let tree = LarkTree(nodes)
        let field = try #require(nodes.indices.last { nodes[$0].role == kAXTextAreaRole as String })
        var walk = ConversationWalk(tree: tree)
        return walk.messages(above: field) ?? ""
    }

    @Test(arguments: Part.allCases)
    func theLegacyWalkNeverTakesASearchLandmarkOrARoleOnlySecureFieldInProcess(part: Part) throws {
        let control = try Self.lines(Self.teams(part.nodes(role: kAXGroupRole as String)))
        #expect(control.contains(Self.result), "control: the plain group's text is not taken: \(control)")
        let text = try Self.lines(Self.teams(part.nodes()))
        #expect(!text.contains(Self.result), "the text under \(part.rawValue) was taken: \(text)")
        for message in LarkConversation.messages { #expect(text.contains(message), "the message \(message) is lacking: \(text)") }
    }

    @Test(arguments: Part.allCases)
    func theLegacyWalkNeverTakesASearchLandmarkOrARoleOnlySecureFieldInTheTeamsRead(part: Part) throws {
        let control = try LarkRun.run(kind: "teams", Self.teams(part.nodes(role: kAXGroupRole as String)))
        LarkRun.expectRead(control, LarkConversation.messages + [Self.result], without: LarkConversation.otherChats, "control: a plain group")
        let report = try LarkRun.run(kind: "teams", Self.teams(part.nodes()))
        LarkRun.expectRead(report, LarkConversation.messages, without: LarkConversation.otherChats + [Self.result], "\(part.rawValue) before the field")
    }

    @Test func aFocusThatMovesToASearchFieldWhileTheMessagesAreCollectedGivesNothing() throws {
        var nodes = LarkConversation.webViewHost()
        let field = LarkRun.name(nodes.count - 1)
        nodes.append(LarkNode(depth: 3, role: kAXTextFieldRole as String, subrole: "AXSearchField"))
        let search = LarkRun.name(nodes.count - 1)
        let newest = LarkRun.name(try #require(nodes.firstIndex { $0.value == LarkConversation.messages[3] }))
        let focusing = "focus\t0.3\t\(field)"
        LarkRun.expectRead(try LarkRun.run(kind: "teams", nodes, script: [focusing]), LarkConversation.messages,
                           without: LarkConversation.otherChats, "control: the focus stays")
        let move = ["nth", newest, "AXValue", "1", "APP", "AXFocusedUIElement", search].joined(separator: "\t")
        let report = try LarkRun.run(kind: "teams", nodes, script: [focusing, move])
        LarkRun.expectNone(report, of: LarkConversation.messages, "the focus moved to a search field during the first value read")
        #expect(report["front"] != "read", "a conversation was given: \(report["frontText"] ?? "")")
    }
}
