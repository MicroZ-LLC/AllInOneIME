import ApplicationServices
import Testing

@Suite(.serialized)
struct LarkInputPageAndColdProbeAcceptanceTests {
    static let inputValue = "Input value: typed but not sent"
    static let embedded = "Embedded page: not-this-chat"

    enum Input: String, CaseIterable, CustomTestStringConvertible {
        case textArea, textField, comboBox
        var testDescription: String { rawValue }

        var role: String {
            switch self {
            case .textArea: return kAXTextAreaRole as String
            case .textField: return kAXTextFieldRole as String
            case .comboBox: return kAXComboBoxRole as String
            }
        }
    }

    enum Depth: String, CaseIterable, CustomTestStringConvertible {
        case directlyBelow, oneGroupDeeper
        var testDescription: String { rawValue }
    }

    static func window(_ input: Input, _ depth: Depth, inside role: String) -> [LarkNode] {
        let frame = LarkReal.row(5)
        var parts = LarkParts.bare()
        var nodes = [LarkNode(depth: 0, role: input.role, value: inputValue, frame: frame)]
        if depth == .oneGroupDeeper { nodes.append(LarkConversation.group(at: 1, frame: frame)) }
        let level = nodes.count
        nodes.append(LarkNode(depth: level, role: role, frame: frame))
        nodes.append(LarkConversation.text(embedded, at: level + 1, frame: frame))
        parts.inList = nodes
        return LarkConversation.window(parts)
    }

    static func expectInputValueUnread(_ report: LarkRun.Report, _ nodes: [LarkNode]) throws {
        let input = try #require(nodes.firstIndex { $0.value == inputValue })
        #expect(LarkRun.reads(report, of: input, "AXValue") == 0, "the input's own value was read")
        LarkRun.expectNone(report, of: [inputValue], "the input's own value")
    }

    @Test(arguments: Input.allCases, Depth.allCases)
    func aPageBelowAnInputInTheMessageListMeansNothingOfTheChatIsTaken(input: Input, depth: Depth) throws {
        let nodes = Self.window(input, depth, inside: "AXWebArea")
        let report = try LarkRun.run(nodes)
        LarkRun.expectNone(report, of: LarkConversation.transcript + [Self.embedded], "a page below a \(input) in the list")
        try Self.expectInputValueUnread(report, nodes)
    }

    @Test(arguments: Input.allCases, Depth.allCases)
    func anInputWithoutAPageInTheMessageListLeavesTheOtherMessagesGiven(input: Input, depth: Depth) throws {
        let nodes = Self.window(input, depth, inside: kAXGroupRole as String)
        let report = try LarkRun.run(nodes)
        LarkRun.expectRead(report, LarkConversation.transcript, without: LarkConversation.outside + [Self.embedded],
                           "a \(input) without a page in the list")
        try Self.expectInputValueUnread(report, nodes)
    }

    static func coldWakes(_ kind: String) throws -> LarkRun.Report {
        let report = try WebViewApps079SelectionChild.run("coldwakes:" + kind)
        try #require(report["settledWakesTree"] != nil, "premise: the child told nothing: \(report)")
        return report
    }

    @Test func aRequestMadeWhileTheLookAtTheFrameworkIsPendingIsNotTurnedAway() throws {
        let report = try Self.coldWakes("lark")
        #expect(report["coldWakesTree"] == "true", "services.wakesTree(Lark) at the first ask: \(report)")
        #expect(report["settledWakesTree"] == "true", "services.wakesTree(Lark) once settled: \(report)")
    }

    @Test func aNativeAppWithAFrameworkOfItsOwnNameIsNotWokenOnceSettled() throws {
        let report = try Self.coldWakes("native")
        #expect(report["settledWakesTree"] == "false", "services.wakesTree(a native app) once settled: \(report)")
    }

    @Test func anAppBuiltLikeLarkWhoseFrameworksCannotBeListedIsNotWoken() throws {
        let report = try Self.coldWakes("unlisted")
        #expect(report["settledWakesTree"] == "false", "services.wakesTree(an app whose frameworks can't be listed): \(report)")
    }
}
