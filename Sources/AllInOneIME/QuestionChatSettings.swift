import AllInOneIMECore
import Foundation

extension SettingsModel {
    private var continueList: [ChatHandoff.Destination] { config.questionContinueIn ?? ChatHandoff.defaultList }

    private var shownContinueIndices: [Int] {
        ChatHandoff.shownIndices(continueList, picked: config.agent, installed: agentInstalled)
    }

    var continueChoices: [ChatHandoff.Destination] { shownContinueIndices.map { continueList[$0] } }

    var missingContinueChoices: [ChatHandoff.Destination] {
        let on = continueChoices, follows = continueList.contains(.atAgent)
        return ChatHandoff.Destination.allCases.filter { destination in
            if ChatHandoff.Destination.buttonOnly.contains(destination) { return false }
            if destination == .atAgent { return !follows && agentInstalled(config.agent) }
            guard !on.contains(destination) else { return false }
            guard let kind = destination.agent else { return true }
            return agentInstalled(kind) && !(follows && kind == config.agent)
        }
    }

    private func agentInstalled(_ kind: AgentKind) -> Bool { AgentAvailability.installed(kind, custom: config.agentCommand) }

    func setContinueIn(_ choices: [ChatHandoff.Destination]) {
        config.questionContinueIn = ChatHandoff.edited(continueList, shown: shownContinueIndices, to: choices, picked: config.agent)
        save()
    }

    func addContinueIn(_ destination: ChatHandoff.Destination) { setContinueIn(continueChoices + [destination]) }

    func removeContinueIn(_ destination: ChatHandoff.Destination) {
        let rest = continueChoices.filter { $0 != destination }
        if !rest.isEmpty { setContinueIn(rest) }
    }
}
