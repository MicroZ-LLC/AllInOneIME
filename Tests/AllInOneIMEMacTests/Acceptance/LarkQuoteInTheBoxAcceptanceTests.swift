import ApplicationServices
import CoreGraphics
import Testing

private func edges(x left: CGFloat, _ right: CGFloat, y top: CGFloat, _ bottom: CGFloat) -> CGRect {
    CGRect(x: left, y: top, width: right - left, height: bottom - top)
}

struct LarkQuote: Sendable {
    static let about = ["Quote: reply to", "Quote: Dana Example", "Quote: their message"]
    static let lines = ["Quote: you said the noodle shop", "Quote: its second line", "Quote: its third line", "Quote: its fourth line"]

    static let oneLine = text(26)
    static let oneLineInAGroup24High = LarkQuote(height: 26, texts: oneLine.texts, inset: 1)
    static let twoLines = text(62)
    static let threeLines = text(88)
    static let fourLines = text(114)

    let height: CGFloat
    let texts: [String]
    var inset: CGFloat = 0
    var above: CGFloat = 11
    var below: CGFloat = 12

    static func text(_ height: CGFloat) -> LarkQuote { LarkQuote(height: height, texts: about + lines.prefix(Int(height / 26))) }
    static func image(_ height: CGFloat) -> LarkQuote { LarkQuote(height: height, texts: []) }

    func nodes(at depth: Int, in frame: CGRect) -> [LarkNode] {
        let group = LarkConversation.group(at: depth, frame: frame)
        guard !texts.isEmpty else { return [group, LarkNode(depth: depth + 1, role: "AXImage", frame: frame)] }
        return [group] + texts.enumerated().map { index, text -> LarkNode in
            let column = CGFloat(min(index, 3)), line = CGFloat(max(index - 3, 0))
            let place = CGRect(x: frame.minX + 150 * column, y: frame.minY + 3 + 28 * line, width: 150, height: 20)
            return LarkConversation.text(text, at: depth + 1, frame: place)
        }
    }
}

struct LarkQuotedBox: CustomTestStringConvertible, Sendable {
    let testDescription: String
    let quote: LarkQuote?
    let typed: Int
    let box: CGRect
    let wrapper: CGRect
    let quoteFrame: CGRect?
    let toolbar: CGRect
    let list: CGRect

    init(_ description: String, quote: LarkQuote? = nil, typed: Int = 1) {
        let top: CGFloat = typed == 1 ? 764 : 752 - 22 * CGFloat(typed)
        let above: CGFloat = top - (quote.map { $0.above + $0.height + $0.below } ?? 13)
        (testDescription, self.quote, self.typed) = (description, quote, typed)
        box = typed == 1 ? edges(x: 744, 1097, y: 764, 786) : edges(x: 744, 1353, y: top, 752)
        wrapper = typed == 1 ? edges(x: 740, 1108, y: 764, 798) : edges(x: 740, 1364, y: top, 752)
        quoteFrame = quote.map { edges(x: 744, 1356, y: top - $0.below - $0.height, top - $0.below).insetBy(dx: 0, dy: $0.inset) }
        toolbar = edges(x: 731, 1367, y: above, 799)
        list = edges(x: 711, 1387, y: 151, above)
    }

    var draft: [String] { [LarkConversation.draft] + (1..<typed).map { "Draft: typed line \($0 + 1)" } }

    func page(_ change: (inout LarkParts) -> Void = { _ in }) throws -> [LarkNode] {
        var parts = LarkParts()
        (parts.listFrame, parts.toolbarFrame) = (list, toolbar)
        change(&parts)
        var nodes = LarkConversation.page(at: 11, parts)
        let start = try #require(nodes.firstIndex { $0.frame == toolbar }, "premise: nothing around the message box and its buttons")
        let end = LarkOverlayMatrixAcceptanceTests.end(of: start, in: nodes)
        nodes.replaceSubrange(start..<end, with: boxAndButtons(at: nodes[start].depth))
        return nodes
    }

    private func boxAndButtons(at depth: Int) -> [LarkNode] {
        var nodes = [LarkConversation.group(at: depth, frame: toolbar)]
        if let quote, let quoteFrame { nodes += quote.nodes(at: depth + 1, in: quoteFrame) }
        nodes.append(LarkConversation.group(at: depth + 1, frame: wrapper))
        nodes.append(LarkNode(depth: depth + 2, role: kAXTextAreaRole as String, value: draft.joined(separator: "\n"),
                              focused: true, axFocused: true, frame: box))
        for (index, line) in draft.enumerated() {
            let top = box.minY + 22 * CGFloat(index)
            nodes.append(LarkConversation.text(line, at: depth + 3, frame: edges(x: box.minX, box.maxX, y: top, top + 22)))
        }
        for index in 0..<9 {
            let left = 1112 + 28 * CGFloat(index), top: CGFloat = typed == 1 ? 764 : 765
            nodes.append(LarkNode(depth: depth + 1, role: kAXButtonRole as String, frame: edges(x: left, left + 20, y: top, top + 20)))
        }
        return nodes
    }
}

@Suite(.serialized)
struct LarkQuoteInTheBoxAcceptanceTests {
    typealias Lists = LarkCompetingListsAcceptanceTests

    static let plain = LarkQuotedBox("no quote, one line typed")
    static let quoted = LarkQuotedBox("a quote, one line typed", quote: .oneLine)
    static let quotedWithThreeLinesTyped = LarkQuotedBox("a quote, three lines typed", quote: .oneLine, typed: 3)
    static let quotedFourLines = LarkQuotedBox("a quote of four lines", quote: .fourLines)
    static let boxes: [LarkQuotedBox] = [
        quoted, quotedWithThreeLinesTyped,
        LarkQuotedBox("a quote whose group is 24 points high", quote: .oneLineInAGroup24High),
        LarkQuotedBox("a quote of two lines", quote: .twoLines),
        LarkQuotedBox("a quote of three lines", quote: .threeLines),
        quotedFourLines,
        LarkQuotedBox("a quote that is an image alone, one line high", quote: .image(26)),
        LarkQuotedBox("a quote that is an image alone, three lines high", quote: .image(88)),
    ]

    static func outcome(_ shape: LarkQuotedBox, _ change: (inout LarkParts) -> Void = { _ in }) throws -> LarkOutcome {
        LarkPane.outcome(try shape.page(change))
    }

    static func expectConversation(_ outcome: LarkOutcome, _ reason: String) {
        LarkPane.expectTranscript(outcome, "\(reason) (\(outcome.refusal ?? "no refusal"))")
    }

    struct Measured: CustomTestStringConvertible, Sendable {
        let shape: LarkQuotedBox
        let box: CGRect
        let wrapper: CGRect
        let toolbar: CGRect
        let quote: CGRect?
        let list: CGRect
        var testDescription: String { shape.testDescription }
    }

    static let measured: [Measured] = [
        Measured(shape: plain, box: edges(x: 744, 1097, y: 764, 786), wrapper: edges(x: 740, 1108, y: 764, 798),
                 toolbar: edges(x: 731, 1367, y: 751, 799), quote: nil, list: edges(x: 711, 1387, y: 151, 751)),
        Measured(shape: quoted, box: edges(x: 744, 1097, y: 764, 786), wrapper: edges(x: 740, 1108, y: 764, 798),
                 toolbar: edges(x: 731, 1367, y: 715, 799), quote: edges(x: 744, 1356, y: 726, 752), list: edges(x: 711, 1387, y: 151, 715)),
        Measured(shape: quotedWithThreeLinesTyped, box: edges(x: 744, 1353, y: 686, 752), wrapper: edges(x: 740, 1364, y: 686, 752),
                 toolbar: edges(x: 731, 1367, y: 637, 799), quote: edges(x: 744, 1356, y: 648, 674), list: edges(x: 711, 1387, y: 151, 637)),
    ]

    @Test(arguments: measured)
    func premiseTheShapeHasThePartsAndTheFramesMeasuredInLark(real: Measured) throws {
        let tree = LarkTree(try real.shape.page())
        let path: [Int] = [tree.focused] + tree.ancestors(of: tree.focused).prefix(3)
        let frames = path.compactMap { tree.nodes[$0].frame }
        #expect(frames == [real.box, real.wrapper, real.toolbar, LarkReal.column], "the message box and its parents are at \(frames)")
        let column = tree.kids[path[3]].compactMap { tree.nodes[$0].frame }
        #expect(column == [real.list, real.toolbar, LarkReal.hint], "the parts of the chat's column are at \(column)")
        let inToolbar = tree.kids[path[2]]
        #expect(inToolbar.count == (real.quote == nil ? 10 : 11), "\(inToolbar.count) parts beside the message box's branch, itself included")
        let first = try #require(inToolbar.first)
        let expected = real.quote ?? real.wrapper
        #expect(tree.nodes[first].frame == expected, "the first of them is not at \(expected)")
        let texts = tree.kids[first].filter { tree.nodes[$0].role == kAXStaticTextRole as String }
        #expect(texts.count == (real.quote == nil ? 0 : 4), "the first of them has \(texts.count) texts")
    }

    @Test(arguments: boxes)
    func theSameMessagesAreReadWithAQuoteInTheBoxAsWithoutIt(shape: LarkQuotedBox) throws {
        let without = try Self.outcome(LarkQuotedBox("the same without the quote", typed: shape.typed))
        Self.expectConversation(without, "control: \(shape.testDescription), the quote taken away")
        let outcome = try Self.outcome(shape)
        Self.expectConversation(outcome, shape.testDescription)
        #expect(outcome.lines == without.lines, "\(shape.testDescription): not the messages read without the quote")
    }

    static let typing: [LarkQuotedBox] = [LarkQuote.oneLine, .twoLines, .threeLines, .fourLines].flatMap { quote in
        (1...12).map { LarkQuotedBox("a quote \(quote.height) points high, \($0) lines typed", quote: quote, typed: $0) }
    }.filter { $0.list.height > $0.toolbar.height }

    @Test(arguments: typing)
    func anyNumberOfTypedLinesGivesTheConversationWhileTheListIsHigherThanTheBoxAndTheQuote(shape: LarkQuotedBox) throws {
        Self.expectConversation(try Self.outcome(shape), shape.testDescription)
    }

    @Test(arguments: [plain] + boxes)
    func theQuotesTextsAndTheDraftAreNeitherReadNorGiven(shape: LarkQuotedBox) throws {
        let tree = LarkTree(LarkConversation.window(around: try shape.page()))
        let watched = LarkWatchedTree(base: tree)
        let outcome = LarkPane.outcome(watched, focused: tree.focused)
        #expect(!outcome.lines.isEmpty, "premise: \(shape.testDescription): nothing was read: \(outcome.refusal ?? "no refusal")")
        let own = (shape.quote?.texts ?? []) + shape.draft
        let given = LarkPane.taken(outcome.lines, from: own)
        #expect(given.isEmpty, "\(shape.testDescription): given with the conversation: \(given)")
        let read = watched.calls.valueReads.map { tree.nodes[$0].value }.filter { value in own.contains { value.contains($0) } }
        #expect(read.isEmpty, "\(shape.testDescription): read: \(read)")
    }

    @Test func aQuotedMessageThatIsAlsoInTheListIsGivenOnceAndInItsPlaceThere() throws {
        for message in LarkConversation.transcript {
            let quote = LarkQuote(height: 26, texts: LarkQuote.about + [message])
            Self.expectConversation(try Self.outcome(LarkQuotedBox("a quote", quote: quote)), "a quote of '\(message)'")
        }
    }

    @Test(arguments: [quoted, quotedFourLines])
    func whereverTheTimeRunsOutTheQuoteIsNeverGivenInPlaceOfTheConversation(shape: LarkQuotedBox) throws {
        let tree = LarkTree(LarkConversation.window(around: try shape.page()))
        let whole = LarkWatchedTree(base: tree)
        Self.expectConversation(LarkPane.outcome(whole, focused: tree.focused), "control: within its time")
        for point in 1...max(1, whole.calls.count) {
            let outcome = LarkPane.outcome(LarkWatchedTree(base: tree, timeUpAfter: point), focused: tree.focused)
            #expect(outcome.lines.isEmpty || outcome.lines == LarkConversation.transcript, "time up after \(point) reads: \(outcome.lines)")
        }
    }

    static func leaving(_ points: CGFloat, typed: Int = 1, image: Bool = false) throws -> LarkQuotedBox {
        let name = "a quoted \(image ? "image" : "text") that leaves \(points) points above the box in its wrapper, lines typed: \(typed)"
        let shape = LarkQuotedBox(name, quote: image ? .image(points - 23) : .text(points - 23), typed: typed)
        try #require(shape.wrapper.minY - shape.toolbar.minY == points, "premise: not \(points) points above the box in its wrapper")
        return shape
    }

    @Test(arguments: [49, 85, 111, 119, 120] as [CGFloat])
    func aQuoteThatLeavesUpTo120PointsAboveTheBoxDoesNotEndTheSearch(points: CGFloat) throws {
        let shape = try Self.leaving(points)
        Self.expectConversation(try Self.outcome(shape), shape.testDescription)
    }

    @Test(arguments: [121, 137, 200] as [CGFloat], [1, 3])
    func aQuoteThatLeavesMoreThan120PointsAboveTheBoxDoesNotEndTheSearchEither(points: CGFloat, typed: Int) throws {
        for image in [false, true] {
            let shape = try Self.leaving(points, typed: typed, image: image)
            Self.expectConversation(try Self.outcome(shape), shape.testDescription)
        }
    }

    @Test(arguments: [49, 120, 121, 137, 200] as [CGFloat])
    func aQuoteAsHighAsTheRoomAboveTheBoxItselfDoesNotEndTheSearch(points: CGFloat) throws {
        let quote = LarkQuote(height: points, texts: LarkQuote.text(points).texts, above: 0, below: 0)
        let shape = LarkQuotedBox("a quote that fills the \(points) points above the box in its wrapper", quote: quote)
        let room = edges(x: 744, 1356, y: shape.toolbar.minY, shape.wrapper.minY)
        try #require(shape.quoteFrame == room && room.height == points, "premise: the quote does not fill the room above the box")
        Self.expectConversation(try Self.outcome(shape), shape.testDescription)
    }

    static func outcome(_ shape: LarkQuotedBox, buttons frames: [CGRect?]) throws -> LarkOutcome {
        var nodes = try shape.page()
        let buttons = nodes.indices.filter { nodes[$0].role == kAXButtonRole as String }
        try #require(buttons.count == 9, "premise: \(buttons.count) buttons")
        for (place, button) in buttons.enumerated() { nodes[button].frame = place < frames.count ? frames[place] : nil }
        return LarkPane.outcome(nodes)
    }

    @Test(arguments: [49, 120, 121, 137, 200] as [CGFloat])
    func buttonsWithoutFramesChangeNothingAndTheQuoteIsNeverGivenAsTheConversation(points: CGFloat) throws {
        let shape = try Self.leaving(points)
        let outcome = try Self.outcome(shape, buttons: [])
        if points > 120 {
            LarkPane.expectNothing(outcome, "\(shape.testDescription), no button has a frame", because: LarkReason.framesUnknown)
        } else {
            Self.expectConversation(outcome, "\(shape.testDescription), no button has a frame")
        }
    }

    @Test(arguments: [-19, 0, 67] as [CGFloat])
    func oneButtonThatEndsLowerThanTheTopOfTheBoxsPartIsEnoughToLeaveATallQuoteOut(top: CGFloat) throws {
        let shape = try Self.leaving(137, typed: 3), start = shape.wrapper.minY + top
        let outcome = try Self.outcome(shape, buttons: [edges(x: 1112, 1132, y: start, start + 20)])
        Self.expectConversation(outcome, "\(shape.testDescription), one button \(top) points below the top of the box's part")
    }

    static func jumpToLatest(endingAt bottom: CGFloat) -> [LarkNode] {
        let frame = edges(x: 1325, 1361, y: bottom - 36, bottom)
        return [LarkNode(depth: 0, role: kAXButtonRole as String, frame: frame), LarkNode(depth: 1, role: "AXImage", frame: frame)]
    }

    @Test(arguments: [plain] + boxes, [0, 16] as [CGFloat])
    func aJumpToLatestButtonAboveTheBoxStillLetsTheListBeRead(shape: LarkQuotedBox, gap: CGFloat) throws {
        let button = Self.jumpToLatest(endingAt: shape.toolbar.minY - gap)
        let before = try Self.outcome(shape) { $0.besideList = button }
        Self.expectConversation(before, "\(shape.testDescription), a button \(gap) points above the box, before the list")
        let after = try Self.outcome(shape) { $0.afterBranch = button }
        Self.expectConversation(after, "\(shape.testDescription), a button \(gap) points above the box, after the box")
    }

    @Test(arguments: [plain, quoted], [0, 16] as [CGFloat])
    func aLevelWhoseOnlyButtonStandsAboveTheBoxsPartIsStillTheOneLookedAt(shape: LarkQuotedBox, gap: CGFloat) throws {
        let button = Self.jumpToLatest(endingAt: shape.toolbar.minY - gap)
        let two = try Self.outcome(shape) { $0.besideList = button + Lists.profileCard() }
        LarkPane.expectNothing(two, "\(shape.testDescription), a button and two lists", because: LarkReason.moreThanOneList)
        let higher = Lists.profileCard(edges(x: 711, 1387, y: 151, 540))
        var nodes = try shape.page { ($0.besideList, $0.besideColumn, $0.list) = (button, higher, false) }
        let column = try #require(nodes.lastIndex { $0.frame == LarkReal.column }, "premise: no column around the list and the box")
        nodes[column].frame = edges(x: 711, 1387, y: 540, 821)
        LarkPane.expectNothing(LarkPane.outcome(nodes), "\(shape.testDescription), a button, no list, a card one level higher", because: LarkReason.noList)
    }

    struct Room: CustomTestStringConvertible, Sendable {
        let shape: LarkQuotedBox
        let points: CGFloat
        let isEnough: Bool
        var testDescription: String { "\(shape.testDescription), \(points) points for the list" }

        func page() throws -> [LarkNode] {
            let bottom = shape.toolbar.minY, top = shape.toolbar.minY - points
            let nodes = try shape.page { $0.listFrame = edges(x: 711, 1387, y: top, bottom) }
            return nodes.map { node -> LarkNode in
                var node = node
                if node.frame == LarkReal.column { node.frame = edges(x: 711, 1387, y: top, 821) }
                return node
            }
        }
    }

    static let rooms: [Room] = [
        Room(shape: quoted, points: 120, isEnough: false), Room(shape: quoted, points: 121, isEnough: true),
        Room(shape: quotedWithThreeLinesTyped, points: 162, isEnough: false),
        Room(shape: quotedWithThreeLinesTyped, points: 163, isEnough: true),
    ]

    @Test(arguments: rooms)
    func aListIsOnlyLookedForWhereTheRoomAboveTheBoxsPartIsMoreThanItsHeightAndMoreThan120Points(room: Room) throws {
        let outcome = LarkPane.outcome(try room.page())
        if room.isEnough {
            Self.expectConversation(outcome, room.testDescription)
        } else {
            LarkPane.expectNothing(outcome, room.testDescription, because: LarkReason.noList)
        }
    }

    @Test(arguments: boxes, Lists.competitors.map(\.0))
    func twoListsAboveABoxWithAQuoteStillMeanNothingIsTaken(shape: LarkQuotedBox, name: String) throws {
        let extra = LarkAnchoredListAcceptanceTests.competitor(name, at: LarkReal.competitor).0
        let outcome = try Self.outcome(shape) { $0.besideList = extra }
        LarkPane.expectNothing(outcome, "\(shape.testDescription), \(name) beside the list", because: LarkReason.moreThanOneList)
    }

    @Test(arguments: boxes, Lists.competitors.map(\.0))
    func aContainerOneLevelHigherIsNeverLookedAtWithAQuoteInTheBox(shape: LarkQuotedBox, name: String) throws {
        let extra = LarkAnchoredListAcceptanceTests.competitor(name, at: shape.list).0
        let both = try Self.outcome(shape) { $0.besideColumn = extra }
        Self.expectConversation(both, "\(shape.testDescription), \(name) one level higher")
        let alone = try Self.outcome(shape) { ($0.besideColumn, $0.list) = (extra, false) }
        LarkPane.expectNothing(alone, "\(shape.testDescription), \(name) one level higher and no list", because: LarkReason.noList)
    }

    enum OtherPart: String, CaseIterable, CustomTestStringConvertible, Sendable {
        case aSmallCard, aLowBarRightAboveTheBox, aLargeCardThatEndsHigher, aLargeCardAfterTheBoxInTheTree
        var testDescription: String { rawValue }

        func add(to parts: inout LarkParts, above edge: CGFloat) {
            switch self {
            case .aSmallCard: parts.besideList = Lists.profileCard(LarkReal.aboveBox)
            case .aLowBarRightAboveTheBox: parts.besideList = Lists.profileCard(edges(x: 711, 1387, y: edge - 40, edge))
            case .aLargeCardThatEndsHigher: parts.besideList = Lists.profileCard(LarkReal.competitor)
            case .aLargeCardAfterTheBoxInTheTree: parts.afterBranch = Lists.profileCard(edges(x: 800, 1100, y: edge - 400, edge))
            }
        }
    }

    @Test(arguments: boxes, OtherPart.allCases)
    func aMissingListNeverLetsAnotherPartBeTakenWithAQuoteInTheBox(shape: LarkQuotedBox, part: OtherPart) throws {
        let outcome = try Self.outcome(shape) {
            $0.list = false
            part.add(to: &$0, above: shape.toolbar.minY)
        }
        LarkPane.expectNothing(outcome, "\(shape.testDescription), no list, \(part)", because: LarkReason.noList)
    }

    @Test(arguments: [plain] + boxes)
    func withNoListAnywhereTheReasonIsStillThatThereIsNoMessageListYet(shape: LarkQuotedBox) throws {
        let missing = try Self.outcome(shape) { $0.list = false }
        LarkPane.expectNothing(missing, "\(shape.testDescription), no list", because: LarkReason.noList)
        let empty = try Self.outcome(shape) { $0.lines = [] }
        LarkPane.expectNothing(empty, "\(shape.testDescription), a list without a message", because: LarkReason.noList)
    }

    static let neverGiven = LarkConversation.outside + LarkQuote.fourLines.texts

    @Test(arguments: [quoted, quotedFourLines])
    func theReadInTheAppGivesTheConversationAndNothingOfTheQuote(shape: LarkQuotedBox) throws {
        let report = try LarkRun.run(LarkConversation.window(around: try shape.page()))
        LarkRun.expectRead(report, LarkConversation.transcript, without: Self.neverGiven, shape.testDescription)
    }

    @Test func aListThatJoinsLateIsReadAndTheQuoteIsNotGivenInTheMeantime() throws {
        let nodes = LarkConversation.window(around: try Self.quoted.page())
        let tree = LarkTree(nodes)
        let column = tree.ancestors(of: tree.focused)[2]
        let parts = tree.kids[column].map { LarkRun.name($0) }
        try #require(tree.nodes[tree.kids[column][0]].frame == Self.quoted.list, "premise: the list is not the first part of the column")
        let report = try LarkRun.run(nodes, script: [
            "focus\t0.25\t\(LarkRun.name(tree.focused))",
            "children\t0.0\t\(LarkRun.name(column))\t\(parts.dropFirst().joined(separator: ","))",
            "children\t2.25\t\(LarkRun.name(column))\t\(parts.joined(separator: ","))",
        ])
        LarkRun.expectRead(report, LarkConversation.transcript, without: Self.neverGiven, "the list joined 2 s after the focus")
    }

    @Test func withNoListTheReadInTheAppEndsAtTheSameTimeLimitWithAQuoteAsWithout() async throws {
        let windows = try [Self.plain, Self.quoted].map { shape in
            LarkConversation.window(around: try shape.page { $0.list = false })
        }
        let ahead = LarkAhead(windows)
        let without = try await ahead.run(windows[0]), with = try await ahead.run(windows[1])
        let (limit, seconds) = (LarkRun.seconds(without), LarkRun.seconds(with))
        #expect(without["front"] != "read" && limit > 4.5, "control: no quote: \(without["front"] ?? "?") after \(limit) s")
        #expect(with["front"] == without["front"], "a quote: \(with["front"] ?? "?"): \(with["frontText"] ?? "")")
        #expect(abs(seconds - limit) < 1, "the read ended after \(seconds) s with a quote and after \(limit) s without")
        LarkRun.expectNone(with, of: LarkQuote.oneLine.texts, "a quote and no list")
    }
}
