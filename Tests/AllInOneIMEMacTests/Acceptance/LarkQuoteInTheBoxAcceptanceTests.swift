import ApplicationServices
import CoreGraphics
import Testing

private func edges(x left: CGFloat, _ right: CGFloat, y top: CGFloat, _ bottom: CGFloat) -> CGRect {
    CGRect(x: left, y: top, width: right - left, height: bottom - top)
}

struct LarkQuote: Sendable {
    static let line = ["Quote: Dana Example", "Quote: wrote", "Quote: you said the noodle shop"]
    static let more = (2...7).map { "Quote: its line \($0)" }
    static let columns = [edges(x: 771, 890, y: 5, 21), edges(x: 889, 893, y: 5, 21), edges(x: 893, 949, y: 5, 21)]

    static let oneLine = text(26)
    static let oneLineInAGroup24High = LarkQuote(height: 26, texts: line, inset: 1)
    static let twoLines = text(62)
    static let threeLines = text(88)
    static let fourLines = text(114)

    let height: CGFloat
    let texts: [String]
    var inset: CGFloat = 0
    var above: CGFloat = 11
    var below: CGFloat = 12

    static func text(_ height: CGFloat) -> LarkQuote { LarkQuote(height: height, texts: line + more.prefix(Int(height / 26) - 1)) }
    static func image(_ height: CGFloat) -> LarkQuote { LarkQuote(height: height, texts: []) }

    func nodes(at depth: Int, in frame: CGRect) -> [LarkNode] {
        let group = LarkConversation.group(at: depth, frame: frame)
        guard !texts.isEmpty else { return [group, LarkNode(depth: depth + 1, role: "AXImage", frame: frame)] }
        let icon = LarkConversation.group(at: depth + 1, frame: CGRect(x: frame.minX, y: frame.minY + 1, width: 23, height: 23))
        return [group, icon] + texts.enumerated().map { index, text -> LarkNode in
            let place = index < 3 ? Self.columns[index] : edges(x: 771, 1171, y: 5, 21).offsetBy(dx: 0, dy: 26 * CGFloat(index - 2))
            return LarkConversation.text(text, at: depth + 1, frame: place.offsetBy(dx: 0, dy: frame.minY))
        }
    }
}

struct LarkQuotedBox: CustomTestStringConvertible, Sendable {
    static let buttons: [(frame: CGRect, groups: Int)] = [
        (edges(x: 1108, 1134, y: 762, 788), 1), (edges(x: 1138, 1164, y: 762, 788), 2), (edges(x: 1168, 1194, y: 762, 788), 1),
        (edges(x: 1198, 1232, y: 762, 788), 1), (edges(x: 1236, 1262, y: 762, 788), 2), (edges(x: 1266, 1292, y: 762, 788), 1),
        (edges(x: 1300, 1336, y: 762, 788), 0), (edges(x: 1336, 1356, y: 762, 788), 0),
    ]

    let testDescription: String
    let quote: LarkQuote?
    let typed: Int
    let box: CGRect
    let wrapper: CGRect
    let quoteFrame: CGRect?
    let toolbar: CGRect
    let empty: CGRect
    let list: CGRect

    init(_ description: String, quote: LarkQuote? = nil, typed: Int = 1) {
        let top: CGFloat = typed == 1 ? 764 : 752 - 22 * CGFloat(typed)
        let above: CGFloat = top - (quote.map { $0.above + $0.height + $0.below } ?? 13)
        (testDescription, self.quote, self.typed) = (description, quote, typed)
        box = typed == 1 ? edges(x: 744, 1097, y: 764, 786) : edges(x: 744, 1353, y: top, 752)
        wrapper = typed == 1 ? edges(x: 740, 1108, y: 764, 798) : edges(x: 740, 1364, y: top, 752)
        quoteFrame = quote.map { edges(x: 744, 1356, y: top - $0.below - $0.height, top - $0.below).insetBy(dx: 0, dy: $0.inset) }
        toolbar = edges(x: 731, 1367, y: above, 799)
        empty = CGRect(x: 732, y: above + 1, width: wrapper.width - 4, height: wrapper.height)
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
        nodes.replaceSubrange(start..<end, with: aroundTheBox(at: nodes[start].depth))
        return nodes
    }

    func aroundTheBox(at depth: Int) -> [LarkNode] {
        var nodes = [LarkConversation.group(at: depth, frame: toolbar)]
        if let quote, let quoteFrame { nodes += quote.nodes(at: depth + 1, in: quoteFrame) }
        nodes.append(LarkConversation.group(at: depth + 1, frame: wrapper))
        nodes.append(LarkNode(depth: depth + 2, role: kAXTextAreaRole as String, value: draft.joined(separator: "\n"),
                              focused: true, axFocused: true, frame: box))
        for (index, line) in draft.enumerated() {
            let row = CGRect(x: box.minX, y: box.minY + 22 * CGFloat(index), width: box.width, height: 22)
            nodes += [LarkConversation.group(at: depth + 3, frame: row), LarkConversation.text(line, at: depth + 4, frame: row.insetBy(dx: 0, dy: 3))]
        }
        for (frame, groups) in Self.buttons {
            nodes += (0..<groups).map { LarkConversation.group(at: depth + 1 + $0, frame: frame) }
            nodes += [LarkNode(depth: depth + 1 + groups, role: kAXButtonRole as String, frame: frame),
                      LarkNode(depth: depth + 2 + groups, role: "AXImage", frame: frame.insetBy(dx: 4, dy: 4))]
        }
        let inside = CGRect(x: 744, y: wrapper.minY, width: empty.width, height: empty.height)
        nodes.append(LarkConversation.group(at: depth + 1, frame: empty))
        return nodes + [LarkConversation.group(at: depth + 2, frame: inside), LarkConversation.group(at: depth + 3, frame: inside)]
    }
}

@Suite(.serialized)
struct LarkQuoteInTheBoxAcceptanceTests {
    typealias Lists = LarkCompetingListsAcceptanceTests

    static let plain = LarkQuotedBox("no quote, one line typed")
    static let quoted = LarkQuotedBox("a quote, one line typed", quote: .oneLine)
    static let quotedWithThreeLinesTyped = LarkQuotedBox("a quote, three lines typed", quote: .oneLine, typed: 3)
    static let quotedWithFiveLinesTyped = LarkQuotedBox("a quote, five lines typed", quote: .oneLine, typed: 5)
    static let quotedFourLines = LarkQuotedBox("a quote of four lines", quote: .fourLines)
    static let boxes: [LarkQuotedBox] = [
        quoted, quotedWithThreeLinesTyped, quotedWithFiveLinesTyped,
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
        let empty: CGRect
        let list: CGRect
        var testDescription: String { shape.testDescription }
    }

    static let measured: [Measured] = [
        Measured(shape: plain, box: edges(x: 744, 1097, y: 764, 786), wrapper: edges(x: 740, 1108, y: 764, 798), toolbar: edges(x: 731, 1367, y: 751, 799),
                 quote: nil, empty: edges(x: 732, 1096, y: 752, 786), list: edges(x: 711, 1387, y: 151, 751)),
        Measured(shape: quoted, box: edges(x: 744, 1097, y: 764, 786), wrapper: edges(x: 740, 1108, y: 764, 798), toolbar: edges(x: 731, 1367, y: 715, 799),
                 quote: edges(x: 744, 1356, y: 726, 752), empty: edges(x: 732, 1096, y: 716, 750), list: edges(x: 711, 1387, y: 151, 715)),
        Measured(shape: quotedWithFiveLinesTyped, box: edges(x: 744, 1353, y: 642, 752), wrapper: edges(x: 740, 1364, y: 642, 752),
                 toolbar: edges(x: 731, 1367, y: 593, 799), quote: edges(x: 744, 1356, y: 604, 630), empty: edges(x: 732, 1352, y: 594, 704),
                 list: edges(x: 711, 1387, y: 151, 593)),
    ]

    @Test(arguments: measured)
    func premiseTheShapeHasThePartsAndTheFramesMeasuredInLark(real: Measured) throws {
        let tree = LarkTree(try real.shape.page())
        let path: [Int] = [tree.focused] + tree.ancestors(of: tree.focused).prefix(3)
        let frames = path.compactMap { tree.nodes[$0].frame }
        #expect(frames == [real.box, real.wrapper, real.toolbar, LarkReal.column], "the message box and its parents are at \(frames)")
        let column = tree.kids[path[3]].compactMap { tree.nodes[$0].frame }
        #expect(column == [real.list, real.toolbar, LarkReal.hint], "the parts of the chat's column are at \(column)")
        let around = tree.kids[path[2]], quote = real.quote.map { [$0] } ?? []
        let expected = quote + [real.wrapper] + LarkQuotedBox.buttons.map(\.frame) + [real.empty]
        #expect(around.compactMap { tree.nodes[$0].frame } == expected, "the parts around the message box are not at \(expected)")
        let direct = around.filter { tree.nodes[$0].role == kAXButtonRole as String }.compactMap { tree.nodes[$0].frame }
        #expect(direct == LarkQuotedBox.buttons.suffix(2).map(\.frame), "the buttons directly beside the message box are at \(direct)")
        let roles = quote.isEmpty ? [] : tree.kids[around[0]].map { tree.nodes[$0].role }
        #expect(quote.isEmpty || roles == ["AXGroup"] + [String](repeating: kAXStaticTextRole as String, count: 3), "the quote's parts are \(roles)")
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
            let quote = LarkQuote(height: 26, texts: LarkQuote.line.prefix(2) + [message])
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

    @Test(arguments: [1, 3, 5])
    func everyHeightOfAQuoteFrom26To200PointsGivesTheConversation(typed: Int) throws {
        let quotes = (26...200).flatMap { [LarkQuote.text(CGFloat($0)), LarkQuote.image(CGFloat($0))] }
        let shapes = quotes.map { LarkQuotedBox("\($0.texts.isEmpty ? "an image" : "a text") \($0.height) points high", quote: $0, typed: typed) }
            .filter { $0.list.height > $0.toolbar.height }
        #expect(typed > 1 || shapes.count == 350, "premise: only \(shapes.count) of 350 quotes leave the room for a list")
        let wrong = try shapes.compactMap { shape -> String? in
            let outcome = try Self.outcome(shape)
            return outcome.lines == LarkConversation.transcript ? nil : "\(shape): \(outcome.refusal ?? "read") \(outcome.lines)"
        }
        #expect(wrong.isEmpty, "\(wrong.count) of \(shapes.count) quotes, lines typed: \(typed): \(wrong.prefix(3))")
    }

    @Test(arguments: [26, 62, 114, 200] as [CGFloat])
    func aQuoteAsHighAsTheRoomAboveTheBoxItselfDoesNotEndTheSearch(points: CGFloat) throws {
        let quote = LarkQuote(height: points, texts: LarkQuote.text(points).texts, above: 0, below: 0)
        let shape = LarkQuotedBox("a quote that fills the \(points) points above the box in its frame", quote: quote)
        let room = edges(x: 744, 1356, y: shape.toolbar.minY, shape.wrapper.minY)
        try #require(shape.quoteFrame == room && room.height == points, "premise: the quote does not fill the room above the box")
        Self.expectConversation(try Self.outcome(shape), shape.testDescription)
    }

    static func outcome(_ shape: LarkQuotedBox, directButtons frames: [CGRect?]) throws -> LarkOutcome {
        var nodes = try shape.page()
        let around = try #require(nodes.first { $0.frame == shape.toolbar }, "premise: nothing around the message box and its buttons")
        let direct = nodes.indices.filter { nodes[$0].role == kAXButtonRole as String && nodes[$0].depth == around.depth + 1 }
        try #require(direct.count == frames.count, "premise: \(direct.count) buttons directly beside the message box's part")
        for (button, frame) in zip(direct, frames) { nodes[button].frame = frame }
        return LarkPane.outcome(nodes)
    }

    @Test(arguments: [26, 62, 114, 200] as [CGFloat])
    func aQuoteBesideButtonsWithoutFramesIsNeverGivenAsTheConversation(height: CGFloat) throws {
        let outcome = try Self.outcome(LarkQuotedBox("a quote", quote: .text(height)), directButtons: [nil, nil])
        LarkPane.expectNothing(outcome, "a quote \(height) points high, no frame for the buttons", because: LarkReason.framesUnknown)
    }

    @Test(arguments: [62, 114] as [CGFloat], [-19, 0, 67] as [CGFloat])
    func oneButtonThatEndsLowerThanTheTopOfTheBoxsPartIsEnoughToLeaveTheQuoteOut(height: CGFloat, top: CGFloat) throws {
        let shape = LarkQuotedBox("a quote \(height) points high, three lines typed", quote: .text(height), typed: 3)
        let start = shape.wrapper.minY + top
        let outcome = try Self.outcome(shape, directButtons: [nil, edges(x: 1336, 1356, y: start, start + 20)])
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
        Room(shape: plain, points: 48, isEnough: false), Room(shape: plain, points: 49, isEnough: true),
        Room(shape: quoted, points: 84, isEnough: false), Room(shape: quoted, points: 85, isEnough: true),
        Room(shape: quotedWithThreeLinesTyped, points: 162, isEnough: false),
        Room(shape: quotedWithThreeLinesTyped, points: 163, isEnough: true),
    ]

    @Test(arguments: rooms)
    func aListIsOnlyLookedForWhereTheRoomAboveTheBoxsPartIsMoreThanItsHeight(room: Room) throws {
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
            case .aLargeCardThatEndsHigher: parts.besideList = Lists.profileCard(edges(x: 800, 1100, y: 160, edge - 60))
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
