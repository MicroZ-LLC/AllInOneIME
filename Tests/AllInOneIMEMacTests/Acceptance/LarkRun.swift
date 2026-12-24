import Foundation
import Testing

enum LarkRun {
    typealias Report = WebViewApps079SelectionChild.Report

    static func name(_ index: Int) -> String { "lark-\(index)" }

    static func run(kind: String = "lark", _ nodes: [LarkNode], script: [String]) throws -> Report {
        let tree = LarkConversation.encoded(nodes)
        let steps = Data(script.joined(separator: "\n").utf8).base64EncodedString()
        let report = try WebViewApps079SelectionChild.run("front:script:\(kind):\(tree):\(steps)")
        #expect(report["front"]?.hasPrefix("not done") == false, "premise: the read didn't end: \(report)")
        return report
    }

    static func run(kind: String = "lark", _ nodes: [LarkNode]) throws -> Report {
        ended(try WebViewApps079SelectionChild.run(way(kind: kind, nodes)))
    }

    static func way(kind: String = "lark", _ nodes: [LarkNode]) -> String {
        "front:tree:\(kind):" + LarkConversation.encoded(nodes)
    }

    static func ended(_ report: Report) -> Report {
        #expect(report["front"]?.hasPrefix("not done") == false, "premise: the read didn't end: \(report)")
        return report
    }

    static func reads(_ report: Report, of element: Int, _ attribute: String) -> Int {
        (report["axCallList"] ?? "").components(separatedBy: "copy|\(name(element))|\(attribute)|").count - 1
    }

    static func seconds(_ report: Report) -> Double { Double(report["frontSeconds"] ?? "") ?? .infinity }

    static func expectRead(_ report: Report, _ texts: [String], without unwanted: [String] = LarkConversation.outside, _ reason: String) {
        let text = report["frontText"] ?? ""
        #expect(report["front"] == "read", "\(reason): the read gave \(report["front"] ?? "?"), not a context: \(report)")
        for message in texts { #expect(text.contains(message), "\(reason): the context lacks \(message): \(text)") }
        for other in unwanted { #expect(!text.contains(other), "\(reason): the context holds \(other): \(text)") }
    }

    static func expectNone(_ report: Report, of texts: [String], _ reason: String) {
        let text = report["frontText"] ?? ""
        for message in texts { #expect(!text.contains(message), "\(reason): the context holds \(message): \(text)") }
    }
}

struct LarkPages {
    var nodes: [LarkNode] = [LarkNode(depth: 0, role: "AXWindow")]
    var webs: [Int] = []

    init(_ first: LarkParts, _ second: LarkParts) {
        for parts in [first, second] {
            nodes += [LarkConversation.group(at: 1), LarkNode(depth: 2, role: "AXScrollArea")]
            webs.append(nodes.count)
            nodes.append(LarkNode(depth: 3, role: "AXWebArea", frame: LarkReal.web))
            nodes += LarkConversation.page(at: 4, parts)
        }
    }

    func name(_ index: Int) -> String { LarkRun.name(index) }

    func range(of page: Int) -> Range<Int> { webs[page]..<(page + 1 < webs.count ? webs[page + 1] - 2 : nodes.count) }

    func composer(_ page: Int) -> String { name(range(of: page).first { nodes[$0].role == "AXTextArea" } ?? 0) }

    func messages(_ page: Int) -> [Int] { range(of: page).filter { nodes[$0].tag == "message" && nodes[$0].role == "AXStaticText" } }

    func list(_ page: Int) -> Int { range(of: page).first { nodes[$0].frame == LarkReal.list } ?? 0 }

    func fill(_ page: Int, _ texts: [String], at seconds: Double) -> [String] {
        zip(messages(page), texts).map { "value\t\(seconds)\t\(name($0))\t\($1)" }
    }

    func run(_ script: [String]) throws -> LarkRun.Report { try LarkRun.run(nodes, script: script) }

    static let pageA = ["A: Are we still on for lunch?", "A: I booked the corner table.", "A: Bring the notes.", "A: See you at one."]
    static let stale = "Stale: the line of another chat"

    static func staleThenComplete() -> LarkParts {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines([stale, "", "", ""], from: 0)
        return parts
    }

    static func answers(_ texts: [String]) -> LarkParts {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines(texts, from: 0)
        return parts
    }

    static func staleThenBlank() -> LarkParts {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines([stale, "   ", "  ", "     "], from: 0)
        return parts
    }

    static func staleThenPresentEmpty() -> LarkParts {
        var parts = LarkParts.bare()
        parts.lines = LarkReal.lines([stale] + Array(repeating: LarkConversation.presentEmpty, count: 3), from: 0)
        return parts
    }

    static func noList() -> LarkParts {
        var parts = LarkParts()
        parts.lines = []
        return parts
    }
}
