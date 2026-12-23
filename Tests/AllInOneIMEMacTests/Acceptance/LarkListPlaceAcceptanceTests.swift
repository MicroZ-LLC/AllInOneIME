import ApplicationServices
import CoreGraphics
import Testing

@Suite(.serialized)
struct LarkListPlaceAcceptanceTests {
    static let second = "Second: a line of another message list"

    static func focusing(_ nodes: [LarkNode]) throws -> String {
        let composer = try #require(nodes.firstIndex { $0.focused }, "premise: no message box")
        return "focus\t0.25\t\(LarkRun.name(composer))"
    }

    static func run(_ nodes: [LarkNode], onRead times: Int, moving: [(Int, CGPoint)]) throws -> LarkRun.Report {
        let oldest = try #require(nodes.firstIndex { $0.value == LarkConversation.earlier[0] }, "premise: no oldest message")
        let sets = moving.flatMap { [LarkRun.name($0.0), "AXPosition", "^\($0.1.x),\($0.1.y)"] }
        let move = (["nth", LarkRun.name(oldest), "AXValue", String(times)] + sets).joined(separator: "\t")
        let report = try LarkRun.run(nodes, script: [try focusing(nodes), move])
        try #require(LarkRun.reads(report, of: oldest, "AXValue") >= times, "premise: nothing ever moved")
        return report
    }

    static func box(_ y: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: LarkReal.box.minX, y: y, width: LarkReal.box.width, height: height)
    }

    static func window(composer frame: CGRect) -> [LarkNode] {
        var parts = LarkParts.bare()
        parts.composerFrame = frame
        return LarkConversation.window(parts)
    }

    static let placesOverTheList: [CGFloat] = [100, 400, 700]

    @Test(arguments: placesOverTheList)
    func aMessageBoxThatIsNotBelowTheListFromTheStartGivesNoConversation(y: CGFloat) throws {
        let report = try LarkRun.run(Self.window(composer: Self.box(y, height: LarkReal.box.height)))
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the message box is at y \(y), its wrappers below the list")
    }

    @Test(arguments: placesOverTheList)
    func aMessageBoxThatLeavesItsPlaceAsTheFirstReadEndsGivesNoConversation(y: CGFloat) throws {
        let nodes = LarkConversation.window(LarkParts.bare())
        let composer = try #require(nodes.firstIndex { $0.focused }, "premise: no message box")
        let report = try Self.run(nodes, onRead: 1, moving: [(composer, CGPoint(x: LarkReal.box.minX, y: y))])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the message box went to y \(y) after the first read")
    }

    @Test(arguments: [box(600, height: 186), box(700, height: 120), LarkReal.box])
    func aMessageBoxThatEndsNoHigherThanItsWrapperStillGetsTheConversation(frame: CGRect) throws {
        let report = try LarkRun.run(Self.window(composer: frame))
        LarkRun.expectRead(report, LarkConversation.transcript, "a message box framed \(frame)")
    }

    struct Sibling {
        static let away = CGRect(x: 1500, y: LarkReal.list.minY, width: LarkReal.list.width, height: LarkReal.list.height)
        static let line = CGRect(x: 1520, y: 400, width: 400, height: 40)

        let nodes: [LarkNode]
        let text: Int

        init() throws {
            var parts = LarkParts.bare()
            parts.besideList = [LarkConversation.group(at: 0, frame: Self.away), LarkConversation.group(at: 1, frame: Self.line),
                                LarkConversation.text(LarkListPlaceAcceptanceTests.second, at: 2, frame: Self.line)]
            let window = LarkConversation.window(parts)
            let found = try #require(window.firstIndex { $0.value == LarkListPlaceAcceptanceTests.second }, "premise: no sibling")
            (nodes, text) = (window, found)
        }

        func moved(to x: CGFloat) -> [(Int, CGPoint)] {
            let inset = Self.line.minX - Self.away.minX
            return [(text - 2, CGPoint(x: x, y: Self.away.minY)), (text - 1, CGPoint(x: x + inset, y: Self.line.minY)),
                    (text, CGPoint(x: x + inset, y: Self.line.minY))]
        }
    }

    @Test func aSiblingThatStaysAwayFromTheListDoesNotStopTheConversation() throws {
        let report = try LarkRun.run(try Sibling().nodes)
        LarkRun.expectRead(report, LarkConversation.transcript, without: LarkConversation.outside + [Self.second], "a sibling elsewhere")
    }

    @Test(arguments: [1, 2])
    func aSiblingThatMovesIntoThePlaceOfASecondListAsAReadEndsMeansNoConversation(read: Int) throws {
        let sibling = try Sibling()
        let report = try Self.run(sibling.nodes, onRead: read, moving: sibling.moved(to: LarkReal.list.minX))
        LarkRun.expectNone(report, of: LarkConversation.transcript + [Self.second], "a second list came during read \(read)")
    }

    @Test(arguments: [1, 2])
    func aSiblingThatMovesOnceElsewhereAndThenStaysDoesNotStopTheConversationForEver(read: Int) throws {
        let sibling = try Sibling()
        let report = try Self.run(sibling.nodes, onRead: read, moving: sibling.moved(to: 2200))
        LarkRun.expectRead(report, LarkConversation.transcript, without: LarkConversation.outside + [Self.second],
                           "a sibling moved elsewhere during read \(read)")
    }

    typealias LastLook = LarkFinalOrderAcceptanceTests

    static func move(_ index: Int, to point: CGPoint) -> (String, String, String) {
        (LarkRun.name(index), "AXPosition", "^\(point.x),\(point.y)")
    }

    static func order(_ lines: [String], in report: LarkRun.Report) -> [String] {
        let text = report["frontText"] ?? ""
        return lines.compactMap { line in text.range(of: line).map { (line, $0.lowerBound) } }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    @Test func wrappersThatLeaveTheListAfterTheSecondReadGiveNoConversation() throws {
        let page = LastLook.Single(LastLook.parts())
        let composer = try #require(page.nodes.firstIndex { $0.focused }, "premise: no message box")
        let box = try #require(page.tree.parents[composer], "premise: no wrapper")
        let toolbar = try #require(page.tree.parents[box], "premise: no outer wrapper")
        let sets = [box, toolbar].map { Self.move($0, to: CGPoint(x: LarkReal.box.minX, y: 100)) }
        let (_, report) = try LastLook.duringTheLastLook(page, hiding: [], sets: sets)
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the wrappers of the message box went above the list")
    }

    @Test func rowsThatSwapPlacesAfterTheSecondReadAreNeverGivenInTheOldOrder() throws {
        let page = LastLook.Single(LastLook.parts())
        let (upper, lower) = (page.index(LarkConversation.messages[1]), page.index(LarkConversation.messages[2]))
        let (higher, deeper) = (try #require(page.nodes[upper].frame), try #require(page.nodes[lower].frame))
        let sets = [Self.move(upper - 1, to: deeper.origin), Self.move(upper, to: deeper.origin),
                    Self.move(lower - 1, to: higher.origin), Self.move(lower, to: higher.origin)]
        let (control, report) = try LastLook.duringTheLastLook(page, hiding: [], sets: sets)
        let old = LarkConversation.transcript
        var new = old
        new.swapAt(LarkConversation.earlier.count + 1, LarkConversation.earlier.count + 2)
        #expect(Self.order(old, in: control) == old, "control: nothing moves: \(control["frontText"] ?? "")")
        #expect(report["front"] != "read" || Self.order(old, in: report) == new,
                "the rows swapped places, the read gave \(report["frontText"] ?? "")")
    }

    @Test func aNewestMessageThatBecomesASecureFieldAfterTheSecondReadIsNeverAskedForOrGiven() throws {
        let page = LastLook.Single(LastLook.parts())
        let newest = page.index(LarkConversation.messages[3])
        let outside = try #require(page.nodes.firstIndex { $0.frame == LastLook.elsewhere }, "premise: nothing outside the column")
        let holder = LarkRun.name(outside)
        let (control, report) = try LastLook.duringTheLastLook(page, hiding: [], sets: [
            (LarkRun.name(newest), "AXSubrole", "AXSecureTextField"),
        ])
        let before = try LastLook.readsBeforeTheSecondLastValue(control, page, holder: holder)
        let pieces = (report["axCallList"] ?? "").components(separatedBy: "copy|\(holder)|AXRole|")
        let after = pieces.dropFirst(before + 1).joined()
        #expect(!after.contains("copy|\(LarkRun.name(newest))|AXValue|"), "the value of the secure field was asked for")
        LarkRun.expectNone(report, of: [LarkConversation.messages[3]], "the newest message became a secure field")
    }
}
