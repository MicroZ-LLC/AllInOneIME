@testable import AllInOneIMECore
@testable import AllInOneIMEWire
import Foundation
import Testing

/// §8: an untrusted client gets AI rewriting and translating of its own text, not what `@question` does. An AI command's
/// later rounds are a conversation's, which goes where `@question` goes (0.7.8: the CLI's session, with the web and its
/// MCP servers: `Converter.runCommand`), so an untrusted client's follow-up is refused as `@question` is; its round 1
/// still runs, and a trusted client's follow-up too.
struct WireConversationPrivilegeTests {
    private let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    private let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    private let enter = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r")

    private func openSession(in engine: TestEngine, peer: WirePeer) throws -> ComposerSession {
        let conn = try #require(engine.server.connect(peer))
        var nextID: UInt32 = 1
        func send(_ msg: ClientMessage) {
            _ = engine.send(ClientFrame(id: nextID, msg), on: conn)
            nextID += 1
        }
        send(.hello(Hello(client: "privilege-client", capabilities: [])))
        send(.open(sid: 1, field: GoldenWriter.notepad))
        send(.focus(sid: 1, focus: 1, field: nil))
        // "@" shows the panel, so that TestHost records the session.
        let key = try #require(GoldenWriter.usKey("@"))
        let wire = WireKey(vk: key.vk, scan: key.scan, text: "@", textIgnoringModifiers: "@", modifiers: [.shift, .leftShift])
        _ = engine.send(ClientFrame(id: nextID, .keyDown(KeyFrame(sid: 1, t: 1100, key: wire))), on: conn)
        return try #require(engine.host.sessions[1])
    }

    private func press(_ events: [KeyEvent], in session: ComposerSession) {
        for event in events { session.run(from: .key) { $0.handleKeyDown(event).effects } }
    }

    private func letters(_ text: String) -> [KeyEvent] {
        text.map { $0 == " " ? KeyEvent(keyCode: VirtualKey.space, characters: " ") : KeyEvent(keyCode: 0, characters: String($0)) }
    }

    /// `@improve hi` sent and answered, then a follow-up asked: what the host was asked to do after round 1's answer.
    private func followUp(peer: WirePeer) throws -> (round1: [String], after: [String], session: ComposerSession) {
        let engine = TestEngine()
        let session = try openSession(in: engine, peer: peer)
        press(letters("improve") + [tab] + letters("hi") + [enter], in: session)
        let round1 = engine.host.performed
        guard case let .translating(id) = session.composer.phase else {
            Issue.record("round 1 not sent: \(session.composer.phase)")
            return (round1, [], session)
        }
        let answer = "```drafts\nHello\n---\nHi there\n```"
        session.run(from: .async) { $0.receive(ConversionResult(versions: [CandidateLine(answer)]), isFinal: true, id: id) }
        #expect(session.composer.isQuestionChat, "\(session.composer.phase)")
        let before = engine.host.performed.count
        press(letters("list my mail") + [enter], in: session)
        return (round1, Array(engine.host.performed.dropFirst(before)), session)
    }

    @Test func anUntrustedClientsFollowUpInAnAICommandsConversationIsRefused() throws {
        let (round1, after, session) = try followUp(peer: WirePeer(pid: 9999, integrity: .untrusted))
        #expect(round1.contains { $0.hasSuffix("startConversion") }, "\(round1)")
        #expect(!after.contains { $0.contains("startRefine") }, "\(after)")
        #expect(after.contains { $0.contains(ComposerSession.untrustedNotice) }, "\(after)")
        #expect(!session.composer.phase.isTranslating, "\(session.composer.phase)")
    }

    @Test func aTrustedClientsFollowUpStillRuns() throws {
        let (round1, after, _) = try followUp(peer: WirePeer(pid: 4242, integrity: .medium))
        #expect(round1.contains { $0.hasSuffix("startConversion") }, "\(round1)")
        #expect(after.contains { $0.hasSuffix("startRefine") }, "\(after)")
    }
}

private extension Composer.Phase {
    var isTranslating: Bool { if case .translating = self { return true } else { return false } }
}
