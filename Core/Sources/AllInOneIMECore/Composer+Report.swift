import Foundation

/// What `@reportissue` asks of the session it runs in (0.7.8): what the input method collected, whether the AI may write
/// the draft, what screenshot ⏎ puts on the clipboard. A composer on its own has none of them: no trace, no AI (the
/// template), no screenshot.
public struct ReportHooks {
    /// The event trace, the app and the recent problems, read as the report starts; `typed`: started by typing the
    /// command (the trace then stops before its trigger, `ReportTrace.lines(at:beforeTrigger:)`).
    public var context: (_ typed: Bool) -> IssueDraft.Context = { _ in IssueDraft.Context() }
    /// Whether the AI writes the draft: AI allowed in the app (not No AI, no secure input), as the session reads it.
    public var usesAI: () -> Bool = { false }
    /// The screenshot ⏎ puts on the clipboard before the page opens, as the panel says it; `typed` as for `context`.
    public var screenshot: (_ typed: Bool) -> ReportScreenshot = { _ in .none }

    public init() {}
}

/// The screenshot that goes with a report (`ReportHooks.screenshot`).
public enum ReportScreenshot: Equatable, Sendable {
    /// The input method's own panel, as it was just before the command was typed.
    case panel
    /// The front window (no panel then; screen recording allowed).
    case window
    /// None: there was no panel, and screen recording isn't allowed (never asked for).
    case notAllowed
    /// None: the shell takes none (the panel says nothing of one).
    case none
}

extension Composer {
    /// What the session is asked to do for `@reportissue` (`Effect.report`).
    public enum ReportStep: Equatable, Sendable {
        /// The AI's draft (request `id`) has `seconds` to come in: then `reportTimedOut(id:)`.
        case deadline(id: Int, seconds: TimeInterval)
        /// Just before the page opens: the screenshot on the clipboard, the panel's as it was before the command was typed
        /// (`panel`: started by typing it, and there was one), else the front window's.
        case copyScreenshot(panel: Bool)
    }

    /// `@reportissue` with `sentence` (maybe empty): the issue to open, shown in the panel to confirm (⏎ opens the page,
    /// Esc goes back). What goes with it is read now (`issueDiagnostics`, `report.context`): the template first
    /// (`pendingIssue`), which the AI's draft replaces as it comes in when the AI may write it (`report.usesAI`), within
    /// `IssueDraft.timeout`. Not during secure input: a password field's text must not end up in an address.
    func startReport(_ command: Command, sentence: String) -> Response {
        guard !secureInputActive() else { return .consumed([.updateMarkedText, .notice(messages.secureInputCommand)]) }
        requestCounter += 1
        result = .empty
        searchResults = []
        highlightOverride = nil
        activeCommand = command
        let context = report.context(!draft.isEmpty)
        let template = IssueDraft.template(sentence: sentence, context: context, diagnostics: issueDiagnostics())
        pendingIssue = template
        guard report.usesAI() else {
            phase = .choosing
            return .consumed([.updateMarkedText, .showPanel])
        }
        let id = requestCounter
        phase = .translating(id: id)
        return .consumed([.updateMarkedText, .showPanel, .startCommand(command, input: IssueDraft.prompt(for: template), id: id),
                          .report(.deadline(id: id, seconds: IssueDraft.timeout))])
    }

    /// The input menu's "Report an Issue…": the same as `@reportissue` with nothing after it, whatever was being typed
    /// (the menu puts it in first). Nothing while secure input is on but its notice.
    public func reportIssue() -> [Effect] {
        startReport(.reportIssue, sentence: "").effects
    }

    /// The row to confirm (⏎ opens the page): the issue's title. While the AI writes it, its title so far, not yet picked.
    var reportChoices: [Choice] {
        guard let issue = pendingIssue else { return [] }
        if case .translating = phase {
            let title = IssueDraft.preview(result.versions.first?.text ?? "").title
            return [Choice(label: "⏎", kind: .issue(issue.url), text: title, isComplete: false)]
        }
        return [Choice(label: "⏎", kind: .issue(issue.url), text: issue.title, isComplete: true)]
    }

    /// The AI's draft as it comes in (`receive`): shown as it is written; once all in, it is the issue (the template when
    /// it has nothing to show).
    func receiveReport(_ newResult: ConversionResult, isFinal: Bool) -> [Effect] {
        result = newResult
        guard isFinal else { return [.showPanel] }
        if let template = pendingIssue, let written = IssueDraft.written(newResult.versions.first?.text ?? "", onto: template) {
            pendingIssue = written
        }
        phase = .choosing
        return [.showPanel]
    }

    /// The AI's draft failed (no provider, no key, the network …): the template is the draft, nothing said of the error.
    func reportFellBack() -> [Effect] {
        result = .empty
        phase = .choosing
        return [.showPanel]
    }

    /// The AI's draft (request `id`) had `IssueDraft.timeout` to come in (`ReportStep.deadline`): still coming, it's given
    /// up and the template is the draft. Nothing for a draft in, given up, or another request.
    public func reportTimedOut(id: Int) -> [Effect] {
        guard phase == .translating(id: id), activeCommand?.kind == .report else { return [] }
        return [.cancelConversion] + reportFellBack()
    }

    /// ⏎ on the issue: the screenshot on the clipboard, then the page opened in the browser, where the user submits it (or
    /// not); nothing is inserted. Its title may be empty: written on GitHub then.
    func openReport(_ url: URL, _ command: Command) -> [Effect] {
        let typed = !draft.isEmpty
        return finish(committing: "") + [.report(.copyScreenshot(panel: typed)), .openLink(url), used(command)]
    }
}
