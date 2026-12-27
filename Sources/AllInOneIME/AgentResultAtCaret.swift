import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@MainActor
enum AgentResultAtCaret {
    private static let timeForField: TimeInterval = 2
    private static let timeToSettle: TimeInterval = 0.25
    private static let pause: Duration = .milliseconds(50)
    nonisolated static let timeForResult: TimeInterval = 5

    static func show(_ result: AgentSpots.ResultNow, in app: String, within time: TimeInterval = timeForResult,
                     where isThere: @escaping @Sendable () -> Bool = { true }, unless isOver: @Sendable () -> Bool) async {
        let field = await settledField(in: app, unless: isOver)
        let start = ProcessInfo.processInfo.systemUptime
        guard let field, let result = await result(), await Task.detached(operation: isThere).value, !isOver(),
              ProcessInfo.processInfo.systemUptime - start < time, field == Field(in: app) else {
            return log.notice("a background task's result isn't shown: none now, no field to put it in, another chat, used meanwhile, or too late")
        }
        field.controller.showAgentResult(result)
    }

    static func hide() { AllInOneIMEInputController.activeController?.hideAgentResult() }

    private static func settledField(in app: String, unless isOver: () -> Bool) async -> Field? {
        let start = ProcessInfo.processInfo.systemUptime
        var (last, since) = (Field?.none, start)
        while !isOver() {
            let (field, now) = (Field(in: app), ProcessInfo.processInfo.systemUptime)
            if field != last { (last, since) = (field, now) }
            if let field, now - since >= timeToSettle { return field }
            guard now - start < timeForField else { return nil }
            try? await Task.sleep(for: pause)
        }
        return nil
    }

    private struct Field: Equatable {
        let controller: AllInOneIMEInputController
        let session: Int

        @MainActor
        init?(in app: String) {
            guard let active = AllInOneIMEInputController.activeController, active.activeApp == app,
                  !active.session.passwordFieldAwaited else { return nil }
            (controller, session) = (active, active.fieldSession)
        }

        static func == (one: Self, other: Self) -> Bool { one.controller === other.controller && one.session == other.session }
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func showAgentResult(_ result: AgentResult) {
        guard !isTypingOut, pendingReplace == nil else { return }
        commitRow()
        TranslateModeShared.listOpen = false
        apply(session.showAgentResult(result), client: nil)
    }

    @MainActor
    func hideAgentResult() {
        guard session.agentResultShown else { return }
        apply(session.hideAgentResult(), client: nil)
    }
}
