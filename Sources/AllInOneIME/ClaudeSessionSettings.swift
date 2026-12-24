import AllInOneIMECore
import SwiftUI

struct AIChoiceSettings: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        let facts = model.aiFacts
        let cards = model.aiCards
        AIChoicesGrid(chosen: cards.chosen, groups: cards.visibleGroups,
                      status: { facts.status($0, config: model.config) }, pick: choose, cancel: collapse)
        .padding(.vertical, 6)
        .settingsRow(.provider, shown: model.spot)
        .onAppear { model.aiPageShown() }
        .onDisappear { model.changeAICards { $0.pageLeft() } }
        .onReceive(NotificationCenter.default.publisher(for: .allInOneIMESettingsReopened).receive(on: RunLoop.main)) { _ in
            if model.spot != .provider { model.changeAICards { $0.pageLeft() } }
        }
    }

    private func collapse() {
        withAnimation(.easeOut(duration: 0.15)) { model.changeAICards { $0.cancel() } }
        if model.spot == .provider { model.spot = nil }
    }

    private func choose(_ choice: AIChoice) { model.chooseAndCollapse(choice) }
}

struct AISectionHeader: View {
    let cli: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            SectionTitle(tr("AI", "AI"), icon: CommandIcons.provider)
            Spacer()
            Text(SettingsSpot.providerNote(cli: cli)).font(.callout).foregroundStyle(.secondary)
        }
    }
}

extension SettingsModel {
    func keyState(_ provider: Provider) -> KeyState {
        let host = HTTPProviders.host(of: config.settings(for: provider))
        return KeyState(keySources[provider]?.sent(by: provider, to: host, savedFor: keyHosts[provider]), ending: keyEndings[provider])
    }

    var persists: Bool { store.persists }

    var aiFacts: AIFacts {
        let keyed: [Provider] = [.anthropic, .gemini, .openai]
        return AIFacts(sessions: sessionAvailability,
                       keys: Dictionary(uniqueKeysWithValues: keyed.map { ($0, keyState($0)) }),
                       hostedSignedIn: account != nil || keyState(.hosted).isSet,
                       awsProfiles: aws.requestProfiles,
                       apple: AppleModel.system.availability)
    }

    var fastConfig: Config? { config.fastConfig(aiFacts) }

    var autocompleteConfig: Config? { config.autocompleteConfig(aiFacts) }

    var autocompleteState: Autocomplete.SwitchState {
        let facts = aiFacts
        var state = Autocomplete.switchState(config, asks: config.autocompleteConfig(facts), signedIn: facts.hostedSignedIn,
                                             cloud: AutocompleteSwitch.cloudState())
        if state.reason == .signIn, looksForSignIn { (state.available, state.reason) = (false, nil) }
        return state
    }

    private var looksForSignIn: Bool { persists && Self.looksUpKeys && keySources[.hosted] == nil }

    func choose(_ choice: AIChoice) {
        if let provider = choice.provider { config.provider = provider }
        cli.wrappedValue = choice.agent.map(QuestionBackend.init)
    }

    func chooseAndCollapse(_ choice: AIChoice) {
        choose(choice)
        withAnimation(.easeOut(duration: 0.15)) { changeAICards { $0.pick(choice) } }
        if spot == .provider { spot = nil }
    }

    var cli: Binding<QuestionBackend?> {
        Binding(get: { self.config.questionBackend }, set: { backend in
            let before = self.config.questionSessionAgent
            self.config.questionBackend = backend
            self.save()
            guard self.persists, self.config.questionSessionAgent != before else { return }
            for session in ClaudeSessionMac.managers.values { session.stop() }
            if backend != nil { self.refreshSessions() }
        })
    }

    func aiPageShown() {
        let cards = aiCards
        let agents = (cards.choosing ? cards.visibleGroups.flatMap(\.choices) : [cards.chosen]).compactMap(\.agent)
        if let cliChecks { cliChecks(agents) } else { refreshSessions(agents) }
    }

    var aiCards: AIPickerState {
        var cards = aiPicker
        if !canSave { cards.cancel() }
        cards.update(chosen: config.ai, groups: AIChoice.groups(apple: aiFacts.apple, keeping: config.ai))
        return cards
    }

    func storeChanged() {
        (UIText.commandTrigger, UIText.magicChord) = (config.commandTrigger, config.magicChord)
        objectWillChange.send()
        if !canSave, aiPicker.choosing { aiPicker.cancel() }
    }

    func changeAICards(_ change: (inout AIPickerState) -> Void) {
        var cards = aiCards
        change(&cards)
        aiPicker = cards
    }

    func point(at spot: SettingsSpot?, search: String? = nil, card: AIChoice? = nil) {
        pointNow(at: spot, search: search, card: card)
        guard card != nil else { return }
        let (pointed, inUse) = (self.spot, config.ai)
        reloadIfChangedOffMain { [weak self] in
            guard let self, config.ai != inUse, self.spot == pointed else { return }
            changeAICards { $0.show(search: nil, target: nil) }
            pointNow(at: spot, search: search, card: card)
        }
    }

    private func pointNow(at spot: SettingsSpot?, search: String?, card: AIChoice?) {
        let spot = spot ?? card.flatMap { $0 == config.ai ? nil : SettingsSpot.provider }
        let cards = spot == .provider && canSave
        if cards || spot != nil || card != nil { changeAICards { $0.show(search: cards ? search : nil, target: cards ? card : nil) } }
        showList(of: spot)
        self.spot = spot
    }

    var spotIDs: [AnyHashable] {
        guard let spot else { return [] }
        let card = spot == .provider ? aiPicker.scrollTarget : nil
        return [AnyHashable(spot.row)] + (card.map { [AnyHashable($0)] } ?? [])
    }

    func pickedCLIShownAgain() {
        guard let agent = config.ai.agent, !aiFacts.status(.cli(agent), config: config).isReady else { return }
        refreshSessions([agent], force: true)
    }

    func refreshSessions(_ agents: [SessionAgent] = SessionAgent.allCases, force: Bool = false) {
        guard persists, !agents.isEmpty else { return }
        ClaudeSessionMac.checkAvailability(agents, force: force) { [weak self] in
            self?.sessionAvailability = ClaudeSessionMac.managers.mapValues(\.availability)
        }
    }
}
