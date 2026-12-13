import Foundation

/// `@reportissue` in a field's session (0.7.8): what the composer's report asks of it (`ReportHooks`), its steps
/// (`Composer.ReportStep`), and the event trace (`ReportTrace`) every event the session handles adds to, in memory
/// (`SessionServices.reportTrace`): the kinds of what happened, never what was typed, and nothing but "paused" while
/// secure input is on or in an app with No AI.
extension InputSession {
    /// What the composer is told of the session for a report, as the report starts.
    func connectReport() {
        composer.report.context = { [weak self] typed in
            guard let self else { return IssueDraft.Context() }
            let trace = services.reportTrace.trace.lines(at: services.uptime(), beforeTrigger: typed)
            return IssueDraft.Context(trace: trace, frontApp: app, problems: services.recentProblems())
        }
        // The AI writes the draft only where AI commands may run (no secure input, a password field, No AI).
        composer.report.usesAI = { [weak self] in
            guard let self else { return false }
            return !nothingLeavesDevice() && composer.aiAllowed()
        }
        // The panel's picture only where one was kept as the command's trigger was typed.
        composer.report.screenshot = { [weak self] typed in
            guard let self else { return .none }
            return services.reportScreenshot(typed && services.reportTrace.pictureKept)
        }
    }

    /// A step of the report's (`Effect.report`).
    func reportStep(_ step: Composer.ReportStep) {
        switch step {
        case let .deadline(id, seconds):
            emit(.startTimer(.reportDraft(id), after: seconds))
        case let .copyScreenshot(panel):
            emit(.platform(.reportPicture(.copy(panel: panel && services.reportTrace.pictureKept))))
        }
    }

    /// `@reportissue`'s draft had its time (`TimerID.reportDraft`): the template, if it is still coming.
    func reportDraftTimedOut(_ id: Int) {
        if composer.phase == .translating(id: id) { log.notice("@reportissue: the AI's draft took too long, the template instead") }
        perform(composer.reportTimedOut(id: id))
    }

    // MARK: - The trace

    /// What the trace compares before and after an event (`traced`).
    struct TraceState {
        var drafting = false
        var composing = false
        var command: Command?
        var candidates = 0
        var highlighted = 0
        var levelTwo = false
        /// An AI request is under way: a command that sends to the AI (or none: `@improve`, Translate as You Type).
        var asking = false
    }

    var traceState: TraceState {
        var asking = false
        if case .translating = composer.phase {
            asking = composer.activeCommand.map { $0.usesAI || $0.kind == .report } ?? true
        }
        return TraceState(drafting: !composer.draft.isEmpty, composing: composer.isComposing, command: composer.draftCommand,
                          candidates: composer.isLevelTwo ? 0 : composer.engineState.candidates.count,
                          highlighted: composer.engineState.highlighted, levelTwo: composer.isLevelTwo, asking: asking)
    }

    /// `event` handled, which the composer was in `before` and the shell is to do `outputs`: what it adds to the trace,
    /// and `outputs` with the panel's picture kept first when the command trigger was typed (`ReportPicture.keepPanel`).
    func traced(_ event: SessionEvent, _ before: TraceState, _ outputs: [SessionOutput]) -> [SessionOutput] {
        let trace = services.reportTrace, now = services.uptime()
        let paused = tracePaused(event)
        let after = traceState
        var outputs = outputs
        if paused { trace.record(.paused, at: now) }
        // The trigger typed (the draft just its trigger: not Translate as You Type's draft, nor one put back), before its
        // own key: what led to it is kept as it is; the panel's picture kept first, as it is before the command list
        // takes its place (if shown).
        if !before.drafting, composer.draft == composer.commandTrigger, trace.triggered(at: now, paused: paused) {
            outputs.insert(.platform(.reportPicture(.keepPanel)), at: 0)
        }
        switch event {
        case let .key(key, _):
            trace.keyDown()
            if !paused { recordKey(key, before, at: now) }
        case let .modifiers(change, _):
            trace.modifiers(change.key, down: change.modifiers, at: now, paused: paused)
        case let .focus(info):
            trace.focused(info.app, at: now, paused: paused)
        case let .pick(row) where !paused && before.candidates > 0:
            trace.record(.candidatePicked(row), at: now)
        case let .task(_, .converted(update, _)) where !paused && before.asking && update.isFinal:
            trace.record(.aiFinished, at: now)
        case let .task(_, .failed(error, _)) where !paused && before.asking:
            trace.record(.aiFailed(errorKind(error)), at: now)
        default:
            break
        }
        if !paused { recordChanges(before, after, outputs, at: now) }
        for case let .panel(model) in outputs { trace.panel(shown: model != nil, at: now, paused: paused) }
        return outputs
    }

    /// Whether nothing of what `event` did is kept: nothing may leave the device, secure input is on in the field's app as
    /// the event tells it (`secureKey` is over by the time the trace sees it), or the app has No AI: the app of the field
    /// the event came for (a key's or a modifier change's, maybe before its focus is told: `keyField`), else the focused
    /// one's.
    private func tracePaused(_ event: SessionEvent) -> Bool {
        var told: FieldContext?
        if case let .key(_, context) = event { told = context }
        if case let .modifiers(_, context) = event { told = context }
        if told?.secure == true || nothingLeavesDevice() { return true }
        return !aiAllowedNow(in: (told?.field ?? keyField ?? field).app)
    }

    /// A key's class, and the candidate it picked (a digit, Space, on level one's candidates).
    private func recordKey(_ key: KeyEvent, _ before: TraceState, at now: TimeInterval) {
        let trace = services.reportTrace
        let keyClass = ReportTrace.KeyClass(key)
        trace.record(.key(keyClass), at: now)
        guard before.candidates > 0, !before.levelTwo else { return }
        if keyClass == .space {
            trace.record(.candidatePicked(before.highlighted), at: now)
        } else if keyClass == .digit, let digit = key.characters.first?.wholeNumberValue, (1...before.candidates).contains(digit) {
            trace.record(.candidatePicked(digit - 1), at: now)
        }
    }

    /// What changed from `before` to `after`, and what `outputs` put in.
    private func recordChanges(_ before: TraceState, _ after: TraceState, _ outputs: [SessionOutput], at now: TimeInterval) {
        let trace = services.reportTrace
        if !before.composing, after.composing { trace.record(.draftOpened, at: now) }
        if before.command == nil, let command = after.command { trace.record(.commandPicked(Self.kindName(command.kind)), at: now) }
        if !before.asking, after.asking { trace.record(.aiStarted, at: now) }
        if after.candidates > 0, after.candidates != before.candidates { trace.record(.candidatesShown(after.candidates), at: now) }
        for output in outputs {
            switch output {
            case let .commit(text), let .commitAfterKey(text), let .typeOut(text), let .replace(text, _):
                trace.record(.commit(text.count), at: now)
            default:
                break
            }
        }
        if before.composing, !after.composing { trace.record(.draftClosed, at: now) }
    }

    /// A command's kind as the trace names it: the kind, never the command's name (a custom one's is the user's).
    static func kindName(_ kind: Command.Kind) -> String {
        switch kind {
        case .convert: return "convert"
        case .generate: return "generate"
        case .terminal: return "terminal"
        case .search: return "search"
        case .run: return "run"
        case .agents: return "agents"
        case .settings: return "settings"
        case .note: return "note"
        case .reminder: return "reminder"
        case .link: return "link"
        case .message: return "message"
        case .report: return "report"
        case .snippet: return "snippet"
        }
    }
}
