import ApplicationServices
import CoreGraphics
import Testing

@Suite(.serialized)
struct LarkOverlayMatrixAcceptanceTests {
    static let overlayText = "Overlay: not a message of this chat"
    static let elsewhereX = 1500.0

    struct Kind: CustomTestStringConvertible, Sendable {
        var role = kAXGroupRole as String
        var subrole = ""
        var isDialog = false
        var testDescription: String { subrole.isEmpty ? role : subrole }

        func node(at depth: Int, frame: CGRect?) -> LarkNode {
            LarkNode(depth: depth, role: role, subrole: subrole, frame: frame)
        }
    }

    static let kinds = [
        Kind(role: "AXPopover"), Kind(role: "AXHelpTag"), Kind(role: "AXMenu"), Kind(role: "AXMenuBar"),
        Kind(role: "AXSheet", isDialog: true), Kind(subrole: "AXApplicationDialog", isDialog: true),
        Kind(subrole: "AXApplicationAlertDialog", isDialog: true), Kind(subrole: "AXApplicationAlert"),
        Kind(subrole: "AXApplicationStatus"), Kind(subrole: "AXUserInterfaceTooltip"),
    ]

    enum Place: String, CaseIterable, CustomTestStringConvertible {
        case inTheList, inARowOfTheList
        case aroundTheList, aroundTheListBelowAPlainGroup
        case aroundTheListAndTheMessageBox, aroundTheMessageBoxAlone
        case aroundEverythingInThePage
        case elsewhereInThePage, smallBesideTheList

        var testDescription: String { rawValue }
        var keepsMessages: Bool { [.inTheList, .inARowOfTheList, .elsewhereInThePage, .smallBesideTheList].contains(self) }
        var textIsAMessageInAPlainGroup: Bool { self == .inTheList || self == .inARowOfTheList }
    }

    static func end(of index: Int, in nodes: [LarkNode]) -> Int {
        nodes.indices.first { $0 > index && nodes[$0].depth <= nodes[index].depth } ?? nodes.count
    }

    static func parent(of index: Int, in nodes: [LarkNode]) throws -> Int {
        try #require(nodes[..<index].lastIndex { $0.depth < nodes[index].depth }, "premise: no parent")
    }

    static func wrap(_ index: Int, of nodes: inout [LarkNode], in kind: Kind) {
        let last = end(of: index, in: nodes)
        var inside = Array(nodes[index..<last])
        for at in inside.indices { inside[at].depth += 1 }
        nodes.replaceSubrange(index..<last, with: [kind.node(at: nodes[index].depth, frame: nodes[index].frame)] + inside)
    }

    static func listIndex(_ nodes: [LarkNode]) throws -> Int {
        try #require(nodes.firstIndex { $0.role == kAXGroupRole as String && $0.frame == LarkReal.list }, "premise: no list")
    }

    static func composerIndex(_ nodes: [LarkNode]) throws -> Int {
        try #require(nodes.firstIndex { $0.focused }, "premise: no message box")
    }

    static func holding(_ kind: Kind, frame: CGRect) -> [LarkNode] {
        [kind.node(at: 0, frame: frame), LarkConversation.text(overlayText, at: 1, frame: frame)]
    }

    static func window(_ kind: Kind, _ place: Place) throws -> [LarkNode] {
        var parts = LarkParts.bare()
        switch place {
        case .inTheList: parts.inList = holding(kind, frame: LarkReal.row(4))
        case .elsewhereInThePage: parts.besidePage = holding(kind, frame: LarkLateDialogAcceptanceTests.elsewhere)
        case .smallBesideTheList: parts.besideList = holding(kind, frame: LarkReal.row(4))
        default: break
        }
        var nodes = LarkConversation.window(parts)
        switch place {
        case .inTheList, .elsewhereInThePage, .smallBesideTheList: break
        case .inARowOfTheList:
            let newest = try #require(nodes.firstIndex { $0.value == LarkConversation.messages[3] })
            let shape = holding(kind, frame: LarkReal.row(4))
            nodes.insert(contentsOf: LarkConversation.shifted(shape, by: nodes[newest].depth), at: newest + 1)
        case .aroundTheList:
            wrap(try listIndex(nodes), of: &nodes, in: kind)
        case .aroundTheListBelowAPlainGroup:
            let list = try listIndex(nodes)
            wrap(list, of: &nodes, in: kind)
            wrap(list, of: &nodes, in: Kind())
        case .aroundTheListAndTheMessageBox:
            wrap(try parent(of: try listIndex(nodes), in: nodes), of: &nodes, in: kind)
        case .aroundTheMessageBoxAlone:
            wrap(try composerIndex(nodes), of: &nodes, in: kind)
        case .aroundEverythingInThePage:
            let web = try #require(nodes.firstIndex { $0.role == "AXWebArea" }, "premise: no page")
            wrap(web + 1, of: &nodes, in: kind)
        }
        return nodes
    }

    @Test(arguments: kinds, Place.allCases)
    func theTextInAnOverlayIsNeverGivenAsTheConversation(kind: Kind, place: Place) throws {
        let report = try LarkRun.run(try Self.window(kind, place))
        let reason = "\(kind.testDescription), \(place)"
        if place.keepsMessages && !kind.isDialog {
            LarkRun.expectRead(report, LarkConversation.transcript, without: LarkConversation.outside + [Self.overlayText], reason)
        } else {
            LarkRun.expectNone(report, of: LarkConversation.transcript + [Self.overlayText], reason)
        }
    }

    @Test(arguments: Place.allCases)
    func theSameShapeWithAPlainGroupGivesTheConversation(place: Place) throws {
        let report = try LarkRun.run(try Self.window(Kind(), place))
        let texts = LarkConversation.transcript + (place.textIsAMessageInAPlainGroup ? [Self.overlayText] : [])
        let unwanted = LarkConversation.outside + (place.textIsAMessageInAPlainGroup ? [] : [Self.overlayText])
        LarkRun.expectRead(report, texts, without: unwanted, "a plain group, \(place)")
    }

    enum Moved: String, CaseIterable, CustomTestStringConvertible {
        case theMessageBox, theMessageBoxAndItsWrappers
        var testDescription: String { rawValue }
    }

    struct Move {
        let nodes: [LarkNode]
        let moved: [Int]
        let oldest: Int

        init(_ what: Moved) throws {
            let window = LarkConversation.window(LarkParts.bare())
            let composer = try LarkOverlayMatrixAcceptanceTests.composerIndex(window)
            let list = try LarkOverlayMatrixAcceptanceTests.listIndex(window)
            let column = try LarkOverlayMatrixAcceptanceTests.parent(of: list, in: window)
            var parts = [composer]
            var current = try LarkOverlayMatrixAcceptanceTests.parent(of: composer, in: window)
            while what == .theMessageBoxAndItsWrappers && current != column {
                parts.append(current)
                current = try LarkOverlayMatrixAcceptanceTests.parent(of: current, in: window)
            }
            let first = try #require(window.firstIndex { $0.value == LarkConversation.earlier[0] }, "premise: no oldest message")
            (nodes, moved, oldest) = (window, parts, first)
        }

        var focusing: String {
            "focus\t0.25\t\(LarkRun.name(nodes.firstIndex { $0.focused } ?? 0))"
        }

        func script(onRead times: Int) throws -> [String] {
            var sets: [String] = []
            for index in moved {
                let frame = try #require(nodes[index].frame, "premise: a part to move has no frame")
                sets += [LarkRun.name(index), "AXPosition", "^\(LarkOverlayMatrixAcceptanceTests.elsewhereX),\(frame.minY)"]
            }
            return [focusing, (["nth", LarkRun.name(oldest), "AXValue", String(times)] + sets).joined(separator: "\t")]
        }

        func expectNone(onRead times: Int, _ reason: String) throws {
            let report = try LarkRun.run(nodes, script: try script(onRead: times))
            try #require(LarkRun.reads(report, of: oldest, "AXValue") >= times, "premise: the message box never moved")
            LarkRun.expectNone(report, of: LarkConversation.transcript, reason)
        }
    }

    @Test(arguments: Moved.allCases)
    func aMessageBoxThatMovesToAnotherColumnAsTheFirstReadEndsGetsNoListThatIsNotAboveIt(what: Moved) throws {
        try Move(what).expectNone(onRead: 1, "\(what) moved during the first complete read")
    }

    @Test(arguments: Moved.allCases)
    func aMessageBoxThatMovesToAnotherColumnAsTheSecondReadEndsIsNotGivenTheOldList(what: Moved) throws {
        try Move(what).expectNone(onRead: 2, "\(what) moved during the second complete read")
    }
}
