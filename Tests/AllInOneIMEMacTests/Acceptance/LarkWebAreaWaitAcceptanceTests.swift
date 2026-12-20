import Foundation
import Testing

@Suite(.serialized)
struct LarkWebAreaWaitAcceptanceTests {
    typealias Report = WebViewApps079SelectionChild.Report

    static let pageA = ["A: Are we still on for lunch?", "A: I booked the corner table.", "A: Bring the notes.", "A: See you at one."]
    static let pageB = LarkConversation.messages
    static let stale = "Stale: the line of another chat"

    struct Pages {
        var nodes: [LarkNode] = []
        var first = 0
        var second = 0

        init(first body: @escaping (Int) -> [LarkNode], second other: @escaping (Int) -> [LarkNode]) {
            nodes = [LarkNode(depth: 0, role: "AXWindow")]
            for (slot, make) in [body, other].enumerated() {
                nodes += [LarkConversation.group(at: 1), LarkNode(depth: 2, role: "AXScrollArea")]
                if slot == 0 { first = nodes.count } else { second = nodes.count }
                nodes.append(LarkNode(depth: 3, role: "AXWebArea"))
                nodes += make(4)
            }
        }

        func name(_ index: Int) -> String { "lark-\(index)" }

        func texts(in web: Int) -> [Int] {
            let end = web == first ? second - 2 : nodes.count
            return (web..<end).filter {
                nodes[$0].role == "AXStaticText" && nodes[$0].value != LarkConversation.draft
            }
        }
    }

    static func run(_ pages: Pages, script: [String]) throws -> Report {
        let tree = LarkConversation.encoded(pages.nodes)
        let steps = Data(script.joined(separator: "\n").utf8).base64EncodedString()
        let report = try WebViewApps079SelectionChild.run("front:script:lark:\(tree):\(steps)")
        #expect(report["front"]?.hasPrefix("not done") == false, "premise: the read didn't end: \(report)")
        return report
    }

    static func staleThenComplete() -> (Int) -> [LarkNode] {
        { depth in LarkConversation.messageList(at: depth, [stale, "", "", ""]) + LarkConversation.composer(at: depth) }
    }

    static func completing(_ pages: Pages, web: Int, texts: [String], at seconds: Double) -> [String] {
        zip(pages.texts(in: web), texts).map { "value\t\(seconds)\t\(pages.name($0))\t\($1)" }
    }

    static func conversation(_ texts: [String]) -> (Int) -> [LarkNode] {
        { depth in LarkConversation.messageList(at: depth, texts) + LarkConversation.composer(at: depth) }
    }

    static func navigationOnly(_ depth: Int) -> [LarkNode] {
        LarkConversation.navigation(at: depth)
    }

    static func expectRead(_ report: Report, _ texts: [String], without unwanted: [String], _ reason: String) {
        let text = report["frontText"] ?? ""
        #expect(report["front"] == "read", "\(reason): the read gave \(report["front"] ?? "?"), not a context: \(report)")
        for message in texts { #expect(text.contains(message), "\(reason): the context lacks \(message): \(text)") }
        for other in unwanted { #expect(!text.contains(other), "\(reason): the context holds \(other): \(text)") }
    }

    @Test func aWebAreaThatGaveNothingDoesNotStopTheNextOnesRead() throws {
        let pages = Pages(first: Self.navigationOnly, second: Self.conversation(Self.pageB))
        let script = ["focus\t0.25\t\(pages.name(pages.first))", "focus\t2.0\t\(pages.name(pages.second))"]
        let report = try Self.run(pages, script: script)
        Self.expectRead(report, Self.pageB, without: LarkConversation.otherChats, "web area A gave nothing, then B took the focus")
    }

    @Test func theNextWebAreasSettlingStartsWhenItGetsTheFocusNotWhenThePreviousOneDid() throws {
        let pages = Pages(first: Self.navigationOnly, second: Self.staleThenComplete())
        let script = ["focus\t0.25\t\(pages.name(pages.first))", "focus\t0.9\t\(pages.name(pages.second))"]
            + Self.completing(pages, web: pages.second, texts: Self.pageB, at: 1.45)
        let report = try Self.run(pages, script: script)
        Self.expectRead(report, Self.pageB, without: [Self.stale] + LarkConversation.otherChats, "B took the focus before A had settled")
    }

    @Test func aFocusThatWentAwayStartsTheSettlingAgain() throws {
        let pages = Pages(first: Self.staleThenComplete(), second: Self.conversation(Self.pageA))
        let script = ["focus\t0.25\t\(pages.name(pages.first))", "blur\t0.55", "focus\t0.95\t\(pages.name(pages.first))"]
            + Self.completing(pages, web: pages.first, texts: Self.pageB, at: 1.5)
        let report = try Self.run(pages, script: script)
        Self.expectRead(report, Self.pageB, without: [Self.stale], "the focus went away and came back")
    }

    @Test func aWebAreaWhoseTextWasCollectedWhileTheFocusLeftItIsNotUsed() throws {
        let pages = Pages(first: Self.conversation(Self.pageA), second: Self.conversation(Self.pageB))
        let focusing = ["focus\t0.25\t\(pages.name(pages.first))"]
        let control = try Self.run(pages, script: focusing)
        Self.expectRead(control, Self.pageA, without: Self.pageB, "control: the focus stays on A")
        let first = try #require(pages.texts(in: pages.first).first)
        let moving = focusing + ["hook\t\(pages.name(first))\tAXValue\t\(pages.name(pages.second))"]
        let report = try Self.run(pages, script: moving)
        let text = report["frontText"] ?? ""
        for message in Self.pageA { #expect(!text.contains(message), "A's text was used though the focus left A while it was collected: \(text)") }
        #expect(report["front"] == "read" || report["front"]?.hasPrefix("refused") == true, "the read ended as \(report["front"] ?? "?")")
    }
}
