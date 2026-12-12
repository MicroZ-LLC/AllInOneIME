@testable import AllInOneIMECore
@testable import AllInOneIMEWire
import Foundation
import Testing

/// Regression tests for Wire trust boundary: untrusted and background clients cannot trigger `.readFrontContext`
/// (including delayed reads after a typing pause) or `.recognizeText`.
struct AuditWirePrivilegeTests {
    private func openSession(in engine: TestEngine, peer: WirePeer) throws -> (ConnectionID, ComposerSession) {
        let conn = try #require(engine.server.connect(peer))
        var nextID: UInt32 = 1
        func send(_ msg: ClientMessage) {
            let id = nextID
            nextID += 1
            _ = engine.send(ClientFrame(id: id, msg), on: conn)
        }
        send(.hello(Hello(client: "audit-client", capabilities: [])))
        send(.open(sid: 1, field: GoldenWriter.notepad))
        send(.focus(sid: 1, focus: 1, field: nil))
        // Opening "@" shows the panel so TestHost records the session.
        try type("@", on: conn, in: engine, startID: 10)
        let session = try #require(engine.host.sessions[1])
        return (conn, session)
    }

    private func type(_ text: String, on conn: ConnectionID, in engine: TestEngine, startID: UInt32 = 100) throws {
        var id = startID
        var t: UInt64 = 1000
        for c in text {
            t += 100
            let k = try #require(GoldenWriter.usKey(c))
            let key = WireKey(vk: k.vk, scan: k.scan, text: String(c), textIgnoringModifiers: String(c),
                              modifiers: k.shift ? [.shift, .leftShift] : [])
            _ = engine.send(ClientFrame(id: id, .keyDown(KeyFrame(sid: 1, t: t, key: key))), on: conn)
            id += 1
        }
    }

    @Test func untrustedWireClientCannotTriggerReadFrontContext() throws {
        #expect(ComposerSession.isPrivileged(.readFrontContext(id: 1)))
        #expect(ComposerSession.isPrivileged(.recognizeText(image: Data(), id: 1)))

        var sawReadFrontContext = false
        var sawRefusalNotice = false
        try Features.$frontContextInTests.withValue(true) {
            let engine = TestEngine()
            let untrustedPeer = WirePeer(pid: 9999, integrity: .untrusted)
            #expect(!untrustedPeer.trusted)
            let (conn, session) = try openSession(in: engine, peer: untrustedPeer)

            session.composer.readsFrontContext = { true }
            try type("improve this?", on: conn, in: engine, startID: 20)

            let performed = engine.host.performed
            sawReadFrontContext = performed.contains { $0.contains("readFrontContext") }
            sawRefusalNotice = performed.contains { $0.contains(ComposerSession.untrustedNotice) }
        }
        #expect(!sawReadFrontContext)
        #expect(sawRefusalNotice)
    }

    @Test func trustedClientLosingForegroundBeforeFrontPauseCannotReadFrontContext() throws {
        var sawReadFrontContext = false
        var sawBackgroundNotice = false
        var stillReading = true
        try Features.$frontContextInTests.withValue(true) {
            let engine = TestEngine()
            engine.host.foreground = true
            let trustedPeer = WirePeer(pid: 4242, integrity: .medium)
            #expect(trustedPeer.trusted)
            let (conn, session) = try openSession(in: engine, peer: trustedPeer)

            session.composer.readsFrontContext = { true }
            // "this" at the end of the draft arms a typing pause (.frontPause) rather than an immediate read.
            try type("improve this", on: conn, in: engine, startID: 20)
            let pauseID = try #require(session.composer.replyState.frontPause?.id)
            #expect(engine.host.performed.contains { $0.contains("frontPause") })
            #expect(!engine.host.performed.contains { $0.contains("readFrontContext") })

            // Client loses foreground before the typing pause completes.
            engine.host.foreground = false
            session.run(from: .async) { $0.frontPaused(id: pauseID) }

            let performed = engine.host.performed
            sawReadFrontContext = performed.contains { $0.contains("readFrontContext") }
            sawBackgroundNotice = performed.contains { $0.contains(ComposerSession.backgroundNotice) }
            stillReading = session.composer.readingFrontContext
        }
        #expect(!sawReadFrontContext)
        #expect(sawBackgroundNotice)
        #expect(!stillReading)
    }

    @Test func untrustedAndBackgroundWireClientsCannotTriggerRecognizeText() throws {
        let image = Data([0x89, 0x50, 0x4E, 0x47])

        // 1. Untrusted client: .recognizeText is refused with untrustedNotice and recognition state is cleared.
        let untrustedEngine = TestEngine()
        let (_, untrustedSession) = try openSession(in: untrustedEngine, peer: WirePeer(pid: 9999, integrity: .untrusted))
        untrustedSession.run(from: .async) { $0.pasteScreenshot(image) }
        #expect(!untrustedEngine.host.performed.contains { $0.contains("recognizeText") })
        #expect(untrustedEngine.host.performed.contains { $0.contains(ComposerSession.untrustedNotice) })
        #expect(!untrustedSession.composer.readingScreenshot)

        // 2. Trusted client in the background: key-origin .recognizeText is refused with backgroundNotice.
        let bgEngine = TestEngine()
        bgEngine.host.foreground = false
        let (_, bgSession) = try openSession(in: bgEngine, peer: WirePeer(pid: 4242, integrity: .medium))
        bgSession.run(from: .key) { $0.pasteScreenshot(image) }
        #expect(!bgEngine.host.performed.contains { $0.contains("recognizeText") })
        #expect(bgEngine.host.performed.contains { $0.contains(ComposerSession.backgroundNotice) })
        #expect(!bgSession.composer.readingScreenshot)
    }
}
