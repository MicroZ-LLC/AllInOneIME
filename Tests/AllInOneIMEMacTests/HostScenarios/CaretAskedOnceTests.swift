import AllInOneIMEMac
import AppKit
import Testing

@MainActor
struct CaretAskedOnceTests {
    static let slowHost: TimeInterval = 0.02

    func composing(_ profile: HostProfile, window: CGRect) throws -> (client: ProfiledTextClient, placed: FieldAnchor.Placed) {
        let text = try HostText(markup: "Hi |")
        let client = ProfiledTextClient(profile, text: text.text, selection: text.selection)
        client.setMarkedText("ni", selectionRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        client.resetCalls()
        client.latency = ["attributes": Self.slowHost, "markedRange": Self.slowHost, "selectedRange": Self.slowHost, "firstRect": Self.slowHost]
        var memory = PanelAnchor.Memory(), lastByApp: [String: CGRect] = [:]
        memory.enter(PanelAnchor.Field(client: ObjectIdentifier(client), app: profile.app, session: 1))
        memory.learnWindow { (window, false) }
        let placed = FieldAnchor.place(in: client, app: profile.app, selection: nil, memory: &memory, lastByApp: &lastByApp,
                                       screens: [ProfiledTextClient.screen], pointer: { CGPoint(x: 5000, y: 5000) }) { _ in nil }
        return (client, placed)
    }

    @Test(arguments: HostProfile.allCases)
    func aTrustedAnswerIsTheOnlyQuestion(_ profile: HostProfile) throws {
        let (client, placed) = try composing(profile, window: ProfiledTextClient.window)
        #expect(placed.placement == PanelAnchor.Placement(rect: placed.told, source: .field))
        #expect(client.calls == ["attributes": 1], "\(client.calls)")
        #expect(client.spent == Self.slowHost)
    }

    @Test func aLineAtTheWindowsLeftEdgeStillAsksForTheCaret() throws {
        let line = ProfiledTextClient.lineOrigin.x + 3 * ProfiledTextClient.characterWidth
        let (client, placed) = try composing(.nstextview, window: CGRect(x: line, y: 80, width: 1000, height: 600))
        #expect(client.calls["attributes"] == 1 && client.calls["firstRect"] == 1, "\(client.calls)")
        #expect(placed.placement.source == .field && placed.told.minX == line, "the line's own place, once the field tells a caret")
    }

    @Test(arguments: [HostProfile.chromium, .electron])
    func aWebFieldIsAskedTwiceOnlyAtTheFirstLetter(_ profile: HostProfile) throws {
        let client = ProfiledTextClient(profile, text: "Hi ")
        var memory = PanelAnchor.Memory(), lastByApp: [String: CGRect] = [:]
        memory.enter(PanelAnchor.Field(client: ObjectIdentifier(client), app: profile.app, session: 1))
        memory.learnWindow { (ProfiledTextClient.window, false) }
        let calls = ["n", "ni", "nih", "niha", "nihao"].map { letters -> [String: Int] in
            client.beginTurn()
            defer { client.endTurn() }
            client.setMarkedText(letters, selectionRange: NSRange(location: letters.count, length: 0),
                                 replacementRange: NSRange(location: NSNotFound, length: 0))
            client.resetCalls()
            _ = FieldAnchor.place(in: client, app: profile.app, selection: nil, memory: &memory, lastByApp: &lastByApp,
                                  screens: [ProfiledTextClient.screen], pointer: { CGPoint(x: 5000, y: 5000) }) { _ in nil }
            return client.calls
        }
        #expect(calls.first?["firstRect"] == 1, "\(calls)")
        #expect(calls.dropFirst().allSatisfy { $0 == ["attributes": 1] }, "\(calls)")
    }
}
