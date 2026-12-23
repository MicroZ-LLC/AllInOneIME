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

    static let overlaysInPlaces = LarkAhead(kinds, Place.allCases) { try window($0, $1) }

    @Test(arguments: kinds, Place.allCases)
    func theTextInAnOverlayIsNeverGivenAsTheConversation(kind: Kind, place: Place) async throws {
        let report = try await Self.overlaysInPlaces.run(try Self.window(kind, place))
        let reason = "\(kind.testDescription), \(place)"
        if place.keepsMessages && !kind.isDialog {
            LarkRun.expectRead(report, LarkConversation.transcript, without: LarkConversation.outside + [Self.overlayText], reason)
        } else {
            LarkRun.expectNone(report, of: LarkConversation.transcript + [Self.overlayText], reason)
        }
    }

    static let plainGroups = LarkAhead([Kind()], Place.allCases) { try window($0, $1) }

    @Test(arguments: Place.allCases)
    func theSameShapeWithAPlainGroupGivesTheConversation(place: Place) async throws {
        let report = try await Self.plainGroups.run(try Self.window(Kind(), place))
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

    enum Above: Int, CaseIterable, CustomTestStringConvertible {
        case directlyAroundTheWebArea = 10, aroundTheScrollArea = 9, severalGroupsHigher = 5, justInsideTheWindow = 1
        var testDescription: String { "\(self)" }
    }

    static func ancestor(_ above: Above, in nodes: [LarkNode]) throws -> Int {
        let web = try #require(nodes.firstIndex { $0.role == "AXWebArea" }, "premise: no page")
        return try #require(nodes[...web].lastIndex { $0.depth == above.rawValue }, "premise: nothing at that depth")
    }

    static func window(_ kind: Kind, _ above: Above) throws -> [LarkNode] {
        var nodes = LarkConversation.window(LarkParts.bare())
        wrap(try ancestor(above, in: nodes), of: &nodes, in: kind)
        return nodes
    }

    static func expectNoConversation(_ kind: Kind, _ above: Above, _ ahead: LarkAhead) async throws {
        let report = try await ahead.run(try window(kind, above))
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the page is in a \(kind.testDescription), \(above)")
    }

    static let overlaysAroundThePage = LarkAhead(kinds, [Above.directlyAroundTheWebArea]) { try window($0, $1) }

    @Test(arguments: kinds)
    func anOverlayThatIsTheParentOfTheWebAreaGivesNoConversation(kind: Kind) async throws {
        try await Self.expectNoConversation(kind, .directlyAroundTheWebArea, Self.overlaysAroundThePage)
    }

    static let higherKinds = [Kind(role: "AXPopover"), Kind(subrole: "AXApplicationStatus")]
    static let higherPlaces = [Above.aroundTheScrollArea, .severalGroupsHigher, .justInsideTheWindow]

    static let overlaysHigher = LarkAhead(higherKinds, higherPlaces) { try window($0, $1) }

    @Test(arguments: higherKinds, higherPlaces)
    func anOverlayHigherAboveTheWebAreaGivesNoConversation(kind: Kind, above: Above) async throws {
        try await Self.expectNoConversation(kind, above, Self.overlaysHigher)
    }

    static let plainContainers = [
        (Kind(), Above.directlyAroundTheWebArea), (Kind(role: "AXScrollArea"), .directlyAroundTheWebArea),
        (Kind(role: "AXSplitGroup"), .directlyAroundTheWebArea), (Kind(role: "AXSplitGroup"), .aroundTheScrollArea),
        (Kind(), .justInsideTheWindow),
    ]

    static let plainContainersAbove = LarkAhead(plainContainers.compactMap { try? window($0.0, $0.1) })

    @Test(arguments: plainContainers)
    func plainContainersAboveTheWebAreaStillGiveTheConversation(kind: Kind, above: Above) async throws {
        let report = try await Self.plainContainersAbove.run(try Self.window(kind, above))
        LarkRun.expectRead(report, LarkConversation.transcript, "a \(kind.testDescription), \(above)")
    }

    @Test(arguments: ["AXDialog", "AXFloatingWindow", "AXStandardWindow"])
    func theWindowsOwnSubroleIsNoOverlay(subrole: String) throws {
        var nodes = LarkConversation.window(LarkParts.bare())
        nodes[0].subrole = subrole
        LarkRun.expectRead(try LarkRun.run(nodes), LarkConversation.transcript, "a window with subrole \(subrole)")
    }

    @Test(arguments: [Above.aroundTheScrollArea, .severalGroupsHigher])
    func anElementAboveTheWebAreaThatDoesNotAnswerItsRoleGivesNoConversation(above: Above) throws {
        let move = try Move(.theMessageBox)
        let silent = LarkRun.name(try Self.ancestor(above, in: move.nodes))
        let report = try LarkRun.run(move.nodes, script: [move.focusing, "failattr\t0.0\t\(silent)\tAXRole\t100000"])
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the role of \(above) is not answered")
    }

    @Test(arguments: [(Above.aroundTheScrollArea, "AXRole", "AXPopover"), (.severalGroupsHigher, "AXSubrole", "AXApplicationStatus")])
    func anOverlayThatAppearsAboveTheWebAreaAsTheSecondReadEndsGivesNoConversation(above: Above, attribute: String,
                                                                                   value: String) throws {
        let move = try Move(.theMessageBox)
        let changed = LarkRun.name(try Self.ancestor(above, in: move.nodes))
        let appear = ["nth", LarkRun.name(move.oldest), "AXValue", "2", changed, attribute, value].joined(separator: "\t")
        let report = try LarkRun.run(move.nodes, script: [move.focusing, appear])
        try #require(LarkRun.reads(report, of: move.oldest, "AXValue") >= 2, "premise: the overlay never appeared")
        LarkRun.expectNone(report, of: LarkConversation.transcript, "\(value) appeared \(above) during the second read")
    }

    static let overlaySubroles = kinds.filter { !$0.subrole.isEmpty }

    static func page(subrole: String) throws -> [LarkNode] {
        var nodes = LarkConversation.window(LarkParts.bare())
        nodes[try ancestor(.directlyAroundTheWebArea, in: nodes)].subrole = subrole
        return nodes
    }

    static let overlayPages = LarkAhead(overlaySubroles.compactMap { try? page(subrole: $0.subrole) })

    @Test(arguments: overlaySubroles)
    func aWebAreaThatCarriesAnOverlaySubroleGivesNoConversation(kind: Kind) async throws {
        let report = try await Self.overlayPages.run(try Self.page(subrole: kind.subrole))
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the page itself is a \(kind.subrole)")
    }

    @Test(arguments: overlaySubroles)
    func aWebAreaThatGetsAnOverlaySubroleAsTheSecondReadEndsGivesNoConversation(kind: Kind) throws {
        let move = try Move(.theMessageBox)
        let web = LarkRun.name(try Self.ancestor(.directlyAroundTheWebArea, in: move.nodes))
        let appear = ["nth", LarkRun.name(move.oldest), "AXValue", "2", web, "AXSubrole", kind.subrole].joined(separator: "\t")
        let report = try LarkRun.run(move.nodes, script: [move.focusing, appear])
        try #require(LarkRun.reads(report, of: move.oldest, "AXValue") >= 2, "premise: the subrole never appeared")
        LarkRun.expectNone(report, of: LarkConversation.transcript, "the page became a \(kind.subrole) during the second read")
    }

    @Test(arguments: ["", "AXLandmarkMain", "AXDocument"])
    func aWebAreaWithNoOverlaySubroleStillGivesTheConversation(subrole: String) throws {
        let report = try LarkRun.run(try Self.page(subrole: subrole))
        LarkRun.expectRead(report, LarkConversation.transcript, "a page with subrole '\(subrole)'")
    }

    static let otherColumnText = "Column: a line of the list in another column"

    static func twoColumns(composer: CGRect, toolbar: CGRect = LarkReal.toolbar, box: CGRect = LarkReal.box) -> [LarkNode] {
        var parts = LarkParts.bare()
        parts.listFrame = CGRect(x: LarkReal.list.minX, y: LarkReal.list.minY, width: 300, height: LarkReal.list.height)
        parts.lines = parts.lines.map {
            var line = $0
            line.frame?.size.width = 250
            return line
        }
        let column = CGRect(x: 1050, y: LarkReal.list.minY, width: 337, height: LarkReal.list.height)
        let row = CGRect(x: 1070, y: 400, width: 250, height: 40)
        parts.besideList = [LarkConversation.group(at: 0, frame: column), LarkConversation.group(at: 1, frame: row),
                            LarkConversation.text(otherColumnText, at: 2, frame: row)]
        parts.toolbarFrame = toolbar
        parts.boxFrame = box
        parts.composerFrame = composer
        return LarkConversation.window(parts)
    }

    @Test func aSecondColumnNotAboveTheMessageBoxIsNotGivenAndTheListAboveItIs() throws {
        let report = try LarkRun.run(Self.twoColumns(composer: LarkReal.box))
        LarkRun.expectRead(report, LarkConversation.transcript, without: LarkConversation.outside + [Self.otherColumnText],
                           "two columns, the message box under the first")
    }

    @Test func aMessageBoxOutsideItsWrappersOverAnotherColumnIsNotGivenThatColumn() throws {
        let frame = CGRect(x: 1150, y: LarkReal.box.minY, width: 200, height: LarkReal.box.height)
        let toolbar = CGRect(x: LarkReal.toolbar.minX, y: LarkReal.toolbar.minY, width: 300, height: LarkReal.toolbar.height)
        let box = CGRect(x: LarkReal.box.minX, y: LarkReal.box.minY, width: 250, height: LarkReal.box.height)
        let report = try LarkRun.run(Self.twoColumns(composer: frame, toolbar: toolbar, box: box))
        LarkRun.expectNone(report, of: [Self.otherColumnText], "the wrappers of the message box stay under the first column")
    }

    static func pageInAPage(dialog: Bool) throws -> [LarkNode] {
        var nodes = LarkConversation.window(LarkParts.bare())
        let web = try ancestor(.directlyAroundTheWebArea, in: nodes)
        wrap(web + 1, of: &nodes, in: Kind(role: "AXWebArea"))
        if dialog {
            let frame = LarkLateDialogAcceptanceTests.elsewhere
            nodes.insert(LarkConversation.group(at: nodes[web].depth + 1, subrole: "AXApplicationDialog", frame: frame), at: web + 1)
        }
        return nodes
    }

    @Test(arguments: [false, true])
    func aDialogInThePageAroundThePageOfTheMessageBoxGivesNoConversation(dialog: Bool) throws {
        let report = try LarkRun.run(try Self.pageInAPage(dialog: dialog))
        if dialog {
            LarkRun.expectNone(report, of: LarkConversation.transcript, "a dialog in the outer page")
        } else {
            LarkRun.expectRead(report, LarkConversation.transcript, "a page in a page with no dialog")
        }
    }

    static let leftOutMarks = [
        "AXApplicationAlertDialog", "AXApplicationDialog", "AXApplicationAlert", "AXApplicationStatus", "AXUserInterfaceTooltip",
        "AXLandmarkBanner", "AXLandmarkSearch", "AXLandmarkNavigation", "AXLandmarkComplementary", "AXApplicationTimer",
        "AXApplicationMarquee", "AXApplicationLog", "AXTabPanel", "AXSecureTextField", "AXSearchField",
    ]

    enum Marked: String, CaseIterable, CustomTestStringConvertible {
        case theWebArea, aGroupAboveTheWebArea, anOuterPage
        var testDescription: String { rawValue }
    }

    static func marked(_ subrole: String, _ place: Marked, _ parts: LarkParts) throws -> [LarkNode] {
        var nodes = LarkConversation.window(parts)
        let web = try ancestor(.directlyAroundTheWebArea, in: nodes)
        switch place {
        case .theWebArea: nodes[web].subrole = subrole
        case .aGroupAboveTheWebArea: nodes[try ancestor(.severalGroupsHigher, in: nodes)].subrole = subrole
        case .anOuterPage:
            wrap(web + 1, of: &nodes, in: Kind(role: "AXWebArea"))
            nodes[web].subrole = subrole
        }
        return nodes
    }

    static let leftOut = LarkAhead(leftOutMarks, Marked.allCases) { try marked($0, $1, LarkParts.bare()) }

    @Test(arguments: leftOutMarks, Marked.allCases)
    func aLeftOutMarkAtOrAboveThePageGivesNoConversation(subrole: String, place: Marked) async throws {
        let report = try await Self.leftOut.run(try Self.marked(subrole, place, LarkParts.bare()))
        LarkRun.expectNone(report, of: LarkConversation.transcript, "\(subrole) on \(place)")
    }

    static let keptMarks = ["", "AXLandmarkMain"]

    static let realShapes = LarkAhead(keptMarks, Marked.allCases) { try marked($0, $1, LarkParts()) }

    @Test(arguments: keptMarks, Marked.allCases)
    func theRealShapeWithTheMainLandmarkOrNoMarkAtOrAboveThePageGivesTheConversation(subrole: String, place: Marked) async throws {
        let report = try await Self.realShapes.run(try Self.marked(subrole, place, LarkParts()))
        LarkRun.expectRead(report, LarkConversation.transcript, "the real shape, '\(subrole)' on \(place)")
    }
}
