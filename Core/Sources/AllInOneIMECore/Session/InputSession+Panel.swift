import Foundation

// MARK: - What the candidate panel is made from, and text selected on it

extension InputSession {
    /// What the panel is made from besides the composer: the settings now, the interface language (`UIText.language`, set
    /// from them), this field's notice, app and last result.
    public func panelPresenter() -> PanelPresenter {
        let config = services.loadSettings()
        let jargon = services.jargon
        return PanelPresenter(config: config, language: UIText.language, app: field.app, notice: notice, elapsed: lastElapsed,
                              fromCache: lastFromCache, hidden: lastHidden, shortened: lastShortened, note: lastNote,
                              answer: lastAnswer, agent: agent,
                              agentCommand: agentCommand, jargon: { jargon(config) }, scriptStatus: services.scriptStatus,
                              chip: services.translateChip, weekStats: { [weekStats = services.weekStats] in weekStats.snapshot(for: .current) })
    }

    /// Part of a conversation's message dragged over on the panel, or nil, a click there (`SessionEvent.selectText`).
    func textSelected(_ selected: ChatTextSelection?) {
        guard let selected else { return perform(composer.clearChatSelection()) }
        perform(composer.selectChatText(row: selected.row, range: selected.range, text: selected.text))
    }

    /// The composer's answer to `key`, with the panel drawn again (`showPanel`) where the key took text selected with the
    /// mouse away and its effects don't show or hide the panel (or a notice draw it) anyway. The key itself does what it
    /// does with nothing selected (`Composer.chatSelectionKey`: ⌘R on an answer just given is the app's, its effects
    /// none), so only the highlight is the session's to redraw.
    func handleKeyDownDrawingChatSelection(_ key: KeyEvent) -> Composer.Response {
        let selected = composer.chatSelected
        var response = composer.handleKeyDown(key)
        guard composer.chatSelected != selected, !response.effects.contains(where: \.drawsPanel) else { return response }
        response.effects.append(.showPanel)
        return response
    }

    /// Before the panel shows again: text selected with the mouse in a message that no longer reads so there (an answer
    /// coming in changed that part of it: `PanelPresenter.stillSelected`) is taken away, so that ⌘C never copies what the
    /// panel doesn't show selected.
    func dropStaleChatSelection() {
        guard composer.chatSelection != nil, panelModel().chat?.selection == nil else { return }
        _ = composer.clearChatSelection()
    }
}

extension Composer.Effect {
    /// The panel drawn again by this effect when it is done (`InputSession.perform`): shown, hidden, or a notice on it.
    fileprivate var drawsPanel: Bool {
        switch self {
        case .showPanel, .hidePanel, .notice: true
        default: false
        }
    }
}
