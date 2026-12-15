import Foundation

// MARK: - What is in front: the web page `@agent` and `@reply` take, the window a request points at

extension InputSession {
    /// `@agent …` being written in a web browser: its page is asked for now, ready by ⏎; the draft given up (Esc, deleted,
    /// refused, another command), it's given back.
    func wakePageIfAgent() {
        // `@reply` with nothing selected, copied or pasted takes the page too.
        let writingAgent = composer.draftCommand == .agent || composer.draftCommand == .reply && composer.replyTakesPage
        if wokenPage != nil, !writingAgent { return releasePage() }
        guard agentPageContext, wokenPage == nil, pageLookedFor != fieldSession, writingAgent else { return }
        pageLookedFor = fieldSession
        guard let page = pageSource() else { return }
        wokenPage = page
        page.wake()
    }

    /// The web page the field is in (`SessionServices.page`), never where the field's text stays here
    /// (`FieldInfo.textStaysHere`: a terminal, a password manager).
    func pageSource() -> PageSource? {
        fieldTextStaysHere ? nil : services.page(app)
    }

    /// The page given back, if `@agent` asked for it.
    func releasePage() {
        wokenPage?.release()
        wokenPage = nil
        pageLookedFor = -1  // written again in this field, asked for again
    }

    /// What the draft has attached, read (`Composer.Effect.recognizeText`: a screenshot's text, on the device, the image
    /// going nowhere; `.readFrontContext`: the window in front; `.frontPause`: the typing pause before a word that ends the
    /// request points at it).
    func readAttached(_ effect: Composer.Effect) {
        switch effect {
        case let .recognizeText(image, id):
            tasks.recognize(image, id: id, languages: ScreenText.languages(services.loadSettings()), with: services.recognizeText)
        case let .readFrontContext(id):
            readFront(id)
        case let .frontPause(id):
            tasks.frontPause(id, after: services.frontPause)
        default:
            break
        }
    }

    /// The answer to `readAttached`, to the composer (`TaskUpdate.recognized`, `.recognitionFailed`, `.front`,
    /// `.frontPaused`).
    func attachedRead(_ update: TaskUpdate) -> [Composer.Effect] {
        switch update {
        case let .recognized(text, image, request):
            return composer.recognized(text, image: image, id: request)
        case let .recognitionFailed(error, request):
            return composer.recognitionFailed(composer.messages.reply.describe(failure: error), id: request)
        case let .front(outcome, request, focus):
            return frontAnswered(outcome, id: request, focus: focus)
        case let .frontPaused(request):
            return composer.frontPaused(id: request)
        default:
            return []
        }
    }

    /// The composer's ways to the window in front, set as the session starts: whether it may be read
    /// (`frontMayBeRead`), and whether this shell reads windows at all (`Composer.readsWindow`: it has a reader); and
    /// whether `@reply` reads the web page itself (`Composer.pageContextApplies`): only with the window in front off
    /// (`Features.frontContext`), as before it. With it on, the page goes only as the window's chip, named before the key
    /// that sends it; where no chip names it, `@reply` goes without it.
    func connectFrontContext() {
        composer.pageContextApplies = { [weak self] in
            self.map { !Features.frontContext && $0.agentPageContext && $0.pageSource() != nil } ?? false
        }
        composer.readsFrontContext = { [weak self] in self?.frontMayBeRead() ?? false }
        composer.frontFieldUntold = { [weak self] in self?.frontFieldUntold() ?? false }
        composer.readsWindow = { [weak self] in self?.services.frontContext != nil }
    }

    /// Whether the composer may ask for the window in front (`Composer.readsFrontContext`): the switch on
    /// (`Config.agentPageContext`), permission to read windows, and a field readable as the selection is (secure input
    /// off, a field known to be no password field; one not asked about yet is asked now, and the window is asked for once it
    /// is told), or a browser's the read tells (`readTellsField`), whose text doesn't stay here (a terminal, a password
    /// manager).
    func frontMayBeRead() -> Bool {
        agentPageContext && !fieldTextStaysHere && (fieldMayBeReadOrAsks() || readTellsField) && services.frontContextAllowed()
    }

    /// Whether the window may not be read only because the field isn't known to be no password field (not told yet, or
    /// the shell couldn't tell), never because it is one, the switch is off or there is no permission
    /// (`Composer.frontFieldUntold`): the action key asks for it anyway, and `readFront` refuses it with a notice
    /// instead of the request going on without a word.
    func frontFieldUntold() -> Bool {
        agentPageContext && !fieldTextStaysHere && passwordField != .yes && !secureInputActive()
            && services.frontContextAllowed() && !frontMayBeRead()
    }

    /// The window in front asked for by the composer (`Composer.Effect.readFrontContext`): the shell's reader
    /// (`SessionServices.frontContext`), made here and run off this thread (`SessionTasks.readFront`). A shell with none
    /// for the app, and a field that may not be read now (`frontMayBeRead`), answer nothing readable at once: nothing waits
    /// for a read that won't come.
    func readFront(_ id: Int) {
        guard frontMayBeRead() else {
            // Which gate, never what is typed: how often a field the shell couldn't tell keeps a window from being read.
            log.notice("front context: not read, password field \(passwordField.map { "\($0)" } ?? "not told yet")")
            return perform(composer.frontContextRefused(.privateField, id: id))
        }
        guard let reader = services.frontContext?(app) else { return perform(composer.frontContextRead(nil, id: id)) }
        tasks.readFront(reader, id: id, focus: fieldSession)
    }

    /// Whether the field is a Chromium browser's, or an Electron app's whose tree the shell wakes (`SessionServices.wakesTree`:
    /// Slack), that the shell couldn't tell apart from a password field, secure input off (`FieldInfo.chromiumBrowser`: its
    /// tree asleep at the focus): the shell's read of the window wakes the tree and tells the focused element itself before
    /// anything is read, so the window may be asked for there. Never a field told to be a password field, nor one not told
    /// yet.
    private var readTellsField: Bool {
        !secureInputActive() && passwordField == .unknown && (currentField.chromiumBrowser || services.wakesTree(currentField.app))
    }

    /// The window's read answered (`TaskUpdate.front`): to the composer, or, not read in time, why not (and whether
    /// something was waiting to be sent). Read, the end of the time it stands for the window (`Composer.aheadFor`) is told
    /// as a pause's (`Composer.aheadStale`: Ask AI's rows' read no longer named once it is over). Read, it says who the
    /// user is in it (`Config.yourName`), wherever it goes (`Prompt.yourName`).
    func frontAnswered(_ outcome: FrontContextOutcome, id: Int, focus: Int) -> [Composer.Effect] {
        switch outcome {
        case var .read(context):
            context?.yourName = services.loadSettings().yourName
            if context != nil { tasks.frontPause(id, after: Composer.aheadFor) }
            return composer.frontContextRead(context, id: id)
        case let .refused(refusal):
            if refusal == .passwordField { passwordFieldTold(true, focus: focus) }
            return composer.frontContextRefused(refusal, id: id)
        case .timedOut:
            let words = InterfaceWords(language: composer.messages.language)
            return composer.frontContextFailed(FrontContext.timedOut(words, sending: composer.startsWhenFrontRead), id: id)
        }
    }

    /// Reads the browser page context (if `@reply` or `@agent` applies), passing the raw `PageContext` (or nil).
    func readPageContext(_ start: @escaping (PageContext?) -> Void) {
        guard agentPageContext, let page = wokenPage ?? pageSource() else { return start(nil) }
        if wokenPage == nil { page.wake() }
        wokenPage = nil
        pageLookedFor = -1
        let log = self.log
        pageWaiters[tasks.readPage(page.reader())] = { context in
            guard let context, !context.isEmpty else {
                log.notice("@agent: no page context")
                return start(nil)
            }
            start(context)
        }
    }

    /// Starts `@reply` with the Chrome page appended when available, keeping escaped-layer ranges for both parts.
    func startReplyWithPage(_ input: String, id: Int, command: Command) {
        let base = PromptText(input, escapedLayers: composer.escapedLayers(for: input))
        readPageContext { [weak self] context in
            guard let self else { return }
            let prompt = context.map { Prompt.replyMessageWithLayers(base, page: $0) } ?? base
            if let context {
                self.log.notice("@agent: page context \(prompt.text.count - input.count) chars")
                if self.composer.isComposing { self.replyWithPage = (input, prompt) }
                _ = context
            }
            self.startConversion(prompt.text, escapedLayers: prompt.escapedLayers, id: id, command: command)
        }
    }

    /// Starts a `@reply` command plan with the Chrome page appended once inner commands finish.
    func startReplyPlanWithPage(outer: Command?, plan: CommandPlan, id: Int) {
        readPageContext { [weak self] context in
            guard let self else { return }
            let page = context.map { Prompt.replyMessageWithLayers(PromptText(""), page: $0) } ?? PromptText("")
            if context != nil { self.log.notice("@agent: page context \(page.text.count) chars") }
            self.startConversion("", id: id, command: outer, plan: plan, replyPage: page)
        }
    }

    /// Resolves the prompt text and escaped-layer ranges for a refinement or follow-up round.
    func refineTarget(for refinement: Refinement) -> (sent: String?, escapedLayers: [NSRange], generates: Bool) {
        switch refinement.request {
        case let .writing(_, input):
            return (nil, composer.escapedLayers(for: input), false)
        case let .command(command, input):
            if command == .reply, let page = replyWithPage, page.input == input {
                return (page.full.text, page.full.escapedLayers, true)
            }
            return (input, composer.escapedLayers(for: input), true)
        }
    }
}
