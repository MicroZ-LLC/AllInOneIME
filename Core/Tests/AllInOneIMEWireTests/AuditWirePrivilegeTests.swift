@testable import AllInOneIMECore
@testable import AllInOneIMEWire
import Foundation
import Testing

/// Regression test for Wire trust boundary: untrusted/background clients cannot trigger .readFrontContext.
struct AuditWirePrivilegeTests {
    @Test func untrustedWireClientCannotTriggerReadFrontContext() {
        #expect(ComposerSession.isPrivileged(.readFrontContext(id: 1)))

        var sawReadFrontContext = false
        var sawRefusalNotice = false
        Features.$frontContextInTests.withValue(true) {
            let engine = TestEngine()
            let untrustedPeer = WirePeer(pid: 9999, integrity: .untrusted)
            #expect(!untrustedPeer.trusted)
            let conn = engine.server.connect(untrustedPeer)!
            var nextID: UInt32 = 1
            func send(_ msg: ClientMessage) -> [EngineMessage] {
                let id = nextID
                nextID += 1
                return engine.send(ClientFrame(id: id, msg), on: conn).map(\.message)
            }
            _ = send(.hello(Hello(client: "untrusted", capabilities: [])))
            _ = send(.open(sid: 1, field: GoldenWriter.notepad))
            _ = send(.focus(sid: 1, focus: 1, field: nil))

            var t: UInt64 = 1000
            func typeStr(_ s: String) {
                for c in s {
                    t += 100
                    let k = GoldenWriter.usKey(c)!
                    let key = WireKey(vk: k.vk, scan: k.scan, text: String(c), textIgnoringModifiers: String(c),
                                      modifiers: k.shift ? [.shift, .leftShift] : [])
                    _ = send(.keyDown(KeyFrame(sid: 1, t: t, key: key)))
                }
            }
            typeStr("@")
            engine.host.sessions[1]?.composer.readsFrontContext = { true }
            typeStr("improve this?")

            let performed = engine.host.performed
            sawReadFrontContext = performed.contains { $0.contains("readFrontContext") }
            sawRefusalNotice = performed.contains { $0.contains(ComposerSession.untrustedNotice) }
        }
        #expect(!sawReadFrontContext)
        #expect(sawRefusalNotice)
    }
}
