import Foundation
import Testing

@Suite(.serialized)
struct AgentResultAtCaretTests {
    @Test func theResultShowsAtTheCaretAndGoesInOnReturn() throws {
        let report = try ControllerOffMainChild.run("agent-result")
        let (text, nothing) = ("Could we make it next Wednesday?", "nothing, typed nothing")
        #expect(report["elsewhere"] == nothing, "it shows in an app it wasn't asked in: \(report)")
        #expect(report["usedMeanwhile"] == nothing, "it shows over what the user went on to: \(report)")
        #expect(report["inAnotherChat"] == nothing, "it shows in a chat it wasn't asked in: \(report)")
        #expect(report["leftMeanwhile"] == nothing, "it shows in the field the user went to while the chat was looked at: \(report)")
        #expect(report["tooLate"] == nothing, "it shows long after the click, once a slow chat was looked at: \(report)")
        #expect(report["back"] == "\(text), typed nothing", "\(report)")
        #expect(report["escape"] == nothing, "\(report)")
        #expect(report["fieldComesLate"] == "\(text), typed nothing", "the field had the focus anew while it waited: \(report)")
        #expect(report["return"] == "nothing, typed \(text)", "\(report)")
        #expect(report["typedOn"] == "nothing, typed \(text)!", "\(report)")
        #expect(report["translating"] == "\(text), typed \(text)!", "Translate as You Type's button takes its place, and Return still puts it in: \(report)")
        #expect(report["closed"] == "nothing, typed \(text)!", "\(report)")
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

        static func show(in app: String, within time: TimeInterval = AgentResultAtCaret.timeForResult,
                         where isThere: @escaping @Sendable () -> Bool = { true }, unless isOver: @escaping @Sendable () -> Bool = { false }) {
            let result = AgentResult(title: "Decline and propose Wednesday", text: "Could we make it next Wednesday?")
            AgentReturnRound.wait { await AgentResultAtCaret.show({ result }, in: app, within: time, where: isThere, unless: isOver) }
        }

        static func refocus() {
            controller.deactivateServer(field)
            controller.activateServer(field)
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
            show(in: field.app, unless: { true })
            say("usedMeanwhile")
            show(in: field.app, where: { false })
            say("inAnotherChat")
            show(in: field.app, where: {
                DispatchQueue.main.sync { MainActor.assumeIsolated { refocus() } }
                return true
            })
            say("leftMeanwhile")
            show(in: field.app, within: 0.1, where: {
                Thread.sleep(forTimeInterval: 0.3)
                return true
            })
            say("tooLate")
            show(in: field.app)
            say("back")
            OffMain.press("\u{1B}", code: 53, into: field)
            say("escape")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                MainActor.assumeIsolated { refocus() }
            }
            show(in: field.app)
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            say("fieldComesLate")
            OffMain.press("\r", code: 36, into: field)
            say("return")
            show(in: field.app)
            OffMain.press("!", code: 18, into: field)
            say("typedOn")
            controller.perform(controller.composer.setTranslateMode(TranslateMode.Session(target: .english)), client: field)
            show(in: field.app)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            say("translating")
            AgentResultAtCaret.hide()
            say("closed")
            controller.perform(controller.composer.setTranslateMode(nil), client: field)
            show(in: field.app)
            controller.deactivateServer(field)
            say("left")
        }
    }
    """#
}
