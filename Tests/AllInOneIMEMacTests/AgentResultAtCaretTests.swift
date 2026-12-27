import Foundation
import Testing

@Suite(.serialized)
struct AgentResultAtCaretTests {
    @Test func theResultShowsAtTheCaretAndGoesInOnReturn() throws {
        let report = try ControllerOffMainChild.run("agent-result")
        let (text, nothing) = ("Could we make it next Wednesday?", "nothing, typed nothing")
        #expect(report["elsewhere"] == nothing, "it shows in an app it wasn't asked in: \(report)")
        #expect(report["usedMeanwhile"] == nothing, "it shows over what the user went on to: \(report)")
        #expect(report["back"] == "\(text), typed nothing", "\(report)")
        #expect(report["escape"] == nothing, "\(report)")
        #expect(report["fieldComesLate"] == "\(text), typed nothing", "the field had the focus anew while it waited: \(report)")
        #expect(report["return"] == "nothing, typed \(text)", "\(report)")
        #expect(report["typedOn"] == "nothing, typed \(text)!", "\(report)")
        #expect(report["left"] == "nothing, typed \(text)!", "\(report)")
        #expect(report["timedOut"] == nil, "\(report)")
    }
}

enum AgentResultHarness {
    static let swift = #"""


    @MainActor
    enum AgentResultRound {
        static let field = OffMainField()
        static var controller: AllInOneIMEInputController { OffMain.controller }

        static func show(in app: String, unless isOver: @escaping @Sendable () -> Bool = { false }) {
            let result = AgentResult(title: "Decline and propose Wednesday", text: "Could we make it next Wednesday?")
            AgentReturnRound.wait { await AgentResultAtCaret.show(result, in: app, unless: isOver) }
        }

        static func say(_ key: String) {
            let panel = CandidatePanel.shared
            let isShown = controller.session.agentResultShown && panel.isShowing
            let shown = isShown ? panel.view.model.rows.map(\.text).joined(separator: "|") : "nothing"
            AgentReturnRound.say(key, "\(shown), typed \(field.document.isEmpty ? "nothing" : field.document)")
        }

        static func run() {
            OffMain.make()
            controller.clientOverride = field
            controller.activateServer(field)
            show(in: "com.example.elsewhere")
            say("elsewhere")
            show(in: field.app) { true }
            say("usedMeanwhile")
            show(in: field.app)
            say("back")
            OffMain.press("\u{1B}", code: 53, into: field)
            say("escape")
            let looks = Locked(initialState: 0)
            show(in: field.app) {
                guard looks.withLock({ $0 += 1; return $0 }) == 3 else { return false }
                MainActor.assumeIsolated {
                    controller.deactivateServer(field)
                    controller.activateServer(field)
                }
                return false
            }
            say("fieldComesLate")
            OffMain.press("\r", code: 36, into: field)
            say("return")
            show(in: field.app)
            OffMain.press("!", code: 18, into: field)
            say("typedOn")
            show(in: field.app)
            controller.deactivateServer(field)
            say("left")
        }
    }
    """#
}
