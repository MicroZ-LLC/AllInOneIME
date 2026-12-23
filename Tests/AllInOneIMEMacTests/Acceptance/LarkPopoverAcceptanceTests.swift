import ApplicationServices
import Testing

@Suite(.serialized)
struct LarkPopoverAcceptanceTests {
    static let overlayText = "Overlay: not a message of this chat"
    static let overlayRoles = ["AXPopover", "AXHelpTag"]

    enum Place: String, CaseIterable, CustomTestStringConvertible {
        case childOfTheList, childOfTheListOneGroupDeeper, inARow, inARowOneGroupDeeper
        var testDescription: String { rawValue }
        var inRow: Bool { self == .inARow || self == .inARowOneGroupDeeper }
        var deeper: Bool { self == .childOfTheListOneGroupDeeper || self == .inARowOneGroupDeeper }
    }

    enum Content {
        case text, page, dialog
    }

    static func overlay(_ role: String, _ place: Place, holding content: Content) -> [LarkNode] {
        let frame = LarkReal.row(4)
        var nodes = [LarkNode(depth: 0, role: role, frame: frame)]
        if place.deeper { nodes.append(LarkConversation.group(at: 1, frame: frame)) }
        let level = nodes.count
        switch content {
        case .text:
            nodes.append(LarkConversation.text(overlayText, at: level, frame: frame))
        case .page:
            nodes.append(LarkNode(depth: level, role: "AXWebArea", frame: frame))
            nodes.append(LarkConversation.text(overlayText, at: level + 1, frame: frame))
        case .dialog:
            nodes.append(LarkConversation.group(at: level, subrole: "AXApplicationDialog", frame: frame))
            nodes.append(LarkConversation.text(overlayText, at: level + 1, frame: frame))
        }
        return nodes
    }

    static func window(_ role: String, _ place: Place, holding content: Content = .text) throws -> [LarkNode] {
        let shape = overlay(role, place, holding: content)
        var parts = LarkParts.bare()
        if !place.inRow { parts.inList = shape }
        var nodes = LarkConversation.window(parts)
        if place.inRow {
            let newest = try #require(nodes.firstIndex { $0.value == LarkConversation.messages[3] })
            nodes.insert(contentsOf: LarkConversation.shifted(shape, by: nodes[newest].depth), at: newest + 1)
        }
        return nodes
    }

    static func expectInOrder(_ report: LarkRun.Report) {
        let text = report["frontText"] ?? ""
        let positions = LarkConversation.transcript.compactMap { text.range(of: $0)?.lowerBound }
        #expect(positions.count == LarkConversation.transcript.count && positions == positions.sorted(),
                "the messages are not all there in screen order: \(text)")
    }

    static let withText = LarkAhead(overlayRoles, Place.allCases) { try window($0, $1) }

    @Test(arguments: overlayRoles, Place.allCases)
    func theTextOfAnOverlayInTheMessageListIsNotGivenAndTheMessagesAre(role: String, place: Place) async throws {
        let report = try await Self.withText.run(try Self.window(role, place))
        LarkRun.expectRead(report, LarkConversation.transcript, without: LarkConversation.outside + [Self.overlayText],
                           "\(role), \(place)")
        Self.expectInOrder(report)
    }

    static let plainGroups = LarkAhead([kAXGroupRole as String], Place.allCases) { try window($0, $1) }

    @Test(arguments: Place.allCases)
    func theSameShapeAsAPlainGroupGivesItsTextAsAMessage(place: Place) async throws {
        let report = try await Self.plainGroups.run(try Self.window(kAXGroupRole as String, place))
        LarkRun.expectRead(report, LarkConversation.transcript + [Self.overlayText], "a group, \(place)")
        Self.expectInOrder(report)
    }

    static let withAPage = LarkAhead(overlayRoles, Place.allCases) { try window($0, $1, holding: .page) }

    @Test(arguments: overlayRoles, Place.allCases)
    func aPageInsideAnOverlayInTheMessageListStillMeansNothingIsTaken(role: String, place: Place) async throws {
        let report = try await Self.withAPage.run(try Self.window(role, place, holding: .page))
        LarkRun.expectNone(report, of: LarkConversation.transcript + [Self.overlayText], "a page in \(role), \(place)")
    }

    static let withADialog = LarkAhead(overlayRoles, Place.allCases) { try window($0, $1, holding: .dialog) }

    @Test(arguments: overlayRoles, Place.allCases)
    func aDialogInsideAnOverlayInTheMessageListStillRefusesThePage(role: String, place: Place) async throws {
        let report = try await Self.withADialog.run(try Self.window(role, place, holding: .dialog))
        LarkRun.expectNone(report, of: LarkConversation.transcript + [Self.overlayText], "a dialog in \(role), \(place)")
    }
}
