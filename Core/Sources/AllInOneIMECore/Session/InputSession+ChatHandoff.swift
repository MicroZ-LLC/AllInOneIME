import Foundation

/// An `@question` conversation going on elsewhere (`ChatHandoff`): where it can, as the settings and this Mac have it,
/// and a coding CLI started with it in Terminal.
extension InputSession {
    /// An `@question` conversation's settings: where it can go on (`ChatHandoff`): the agents installed, the one `@agent`
    /// hands to first; where the conversation's button goes when a provider answers (`Composer.providerContinue`); what
    /// the hand-off says in the interface language.
    func applyChatSettings(_ config: Config) {
        let installed = services.agentInstalled
        let choices = ChatHandoff.choices(config.questionContinueIn, picked: config.agent, installed: { installed($0, config.agentCommand) })
        // The questions go to the input method's session: going on in it offered first.
        let sessionAgent = config.questionSessionAgent
        composer.questionSession = sessionAgent.flatMap { services.converter.questionSessions[$0] } != nil
        composer.questionSessionAgent = sessionAgent ?? .claude
        composer.handoffChoices = composer.questionSession ? ChatHandoff.withSession(choices, agent: sessionAgent ?? .claude) : choices
        composer.pickedAgent = installed(config.agent, config.agentCommand) ? config.agent : nil
        composer.providerContinue = providerContinue(config)
        composer.userGuidePath = services.converter.userGuideFile?.path
        let language = UIText.language
        if let made = chatMessages, made.language == language {
            composer.chatMessages = made.messages
        } else {
            let messages = Composer.ChatMessages.make(language: language)
            chatMessages = (language, messages)
            composer.chatMessages = messages
        }
    }

    /// Where the conversation's button goes when a provider answers (owner 2026-12-15): its model's maker's CLI, found as
    /// ⌘⏎'s agents are (a program by itself as a custom agent's command), else its app by bundle id, else its web chat.
    /// Nil: the model is another maker's. Where the questions go to the input method's session, the button goes there
    /// once the provider answered in the session's place (`Composer.continueTarget`).
    private func providerContinue(_ config: Config) -> ChatHandoff.Destination? {
        guard let maker = ChatHandoff.maker(of: config) else { return nil }
        let (installed, app) = (services.agentInstalled, services.appInstalled)
        return ChatHandoff.continueDestination(maker, program: { installed(.custom, [$0]) }, app: app)
    }

    /// Who answered `update` (`lastAnswer`: the panel's footer). The provider, in an `@question` conversation: noted
    /// (`Composer.providerAnswered`), for where the questions go to the input method's session it answered in the
    /// session's place, which then hasn't the conversation (owner 2026-12-15: Kiro CLI resumed an empty chat).
    func answer(of update: ConversionUpdate) -> PanelPresenter.Answer? {
        if update.answeredBy == .provider, let conversation = composer.questionConversation?.id {
            composer.providerAnswered = conversation
        }
        return update.answeredBy.map { PanelPresenter.Answer(by: $0, newConversation: update.newConversation, tokens: update.tokens) }
    }

    /// An `@question` conversation handed to `kind` (`ChatHandoff`): started in a terminal as `@agent` starts it, the
    /// conversation its first message. A custom agent without a command isn't offered; one emptied meanwhile starts nothing.
    func handOff(_ prompt: String, to kind: AgentKind) {
        handOff(prompt, arguments: kind.terminalArguments(custom: agentCommand), name: kind.rawValue)
    }

    /// The same with what runs in Terminal (`arguments`, the prompt their last; nil: nothing to run), `name` for the log.
    func handOff(_ prompt: String, arguments: [String]?, name: String) {
        guard let arguments else {
            log.error("@question: no command for the custom agent")
            return
        }
        do {
            try services.continueInAgent(arguments, prompt)
            log.notice("@question: conversation handed to \(name) (\(prompt.count) chars)")
        } catch {
            log.error("@question: could not start the terminal: \(String(describing: error))")
            say(UIText.describe(error))
        }
    }
}
