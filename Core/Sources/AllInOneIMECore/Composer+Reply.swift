import Foundation

// MARK: - @reply, and a screenshot pasted into a draft

/// What ⌃V (or ⌘V where a draft takes pastes) found on the clipboard, as the shell read it: its text first, else an image
/// (PNG or TIFF, not marked concealed or transient), else nothing. Nothing is read during secure input.
public enum ClipboardContent: Equatable, Sendable {
    case text(String)
    case image(Data)
    case none
}

/// `@reply` writes three replies to the message being answered (`ReplyContext`): the text selected, a message copied and
/// pasted in, or a screenshot pasted with ⌃V, read on the device. A screenshot pasted into any other command works too:
/// the AI's commands take its text as context (`@question`) or as the text to work on (`@translate`, as a selection
/// would be), the others get it pasted as text (`@note` keeps its lines). The panel shows what is attached (`attachment`);
/// ⌫ with nothing typed after the command takes it away.
extension Composer {
    /// What the draft has besides its text.
    public enum Attachment: Equatable, Sendable {
        /// A screenshot pasted in (⌃V with an image on the clipboard), being read or read.
        case screenshot(Screenshot)
        /// A message copied and pasted into `@reply` (its lines kept, at most `ReplyContext.Limits.message`).
        case copiedText(String)
        /// The window the field is in, read for a request that points at it (Composer+FrontContext.swift).
        case front(Front)
    }

    public enum Screenshot: Equatable, Sendable {
        /// Its text is being read on the device (`Effect.recognizeText`).
        case recognizing
        case ready(ScreenText)
    }

    /// The most of an image ⌃V takes (a screenshot is far smaller).
    public static let maxImageBytes = 30 * 1024 * 1024

    /// The instruction ⌘R sends for three more replies (`handleReplyKey`).
    public static let moreReplies = "Write three different replies."

    /// What the draft has besides its text (nil: nothing).
    public internal(set) var attachment: Attachment? {
        get { replyState.attachment }
        set { replyState.attachment = newValue }
    }

    /// The text around the caret in the field, without the draft (set by the shell; nil: none, or not to be read: secure
    /// input). `@reply` sends it as context.
    public var readFieldText: () -> FieldText? {
        get { replyState.readFieldText }
        set { replyState.readFieldText = newValue }
    }

    /// Whether `@reply` here takes the web page along (Chrome with its switch on, set by the shell): then it goes with
    /// nothing else to reply to, the page being the context.
    public var pageContextApplies: () -> Bool {
        get { replyState.pageContextApplies }
        set { replyState.pageContextApplies = newValue }
    }

    /// The provider requests go to (`Config.provider`, set by the shell): the on-device model gets a shorter screenshot
    /// (`ReplyContext.Limits.screenshotOnDevice`).
    public var provider: Provider {
        get { replyState.provider }
        set { replyState.provider = newValue }
    }

    /// What `@reply` was sent with (nil before it runs): the shell puts the outputs of commands inside its text into it
    /// (`@reply tell her @stock AAPL is up`: `Effect.startPlan`, then `Prompt.replyMessage` with the text they make).
    public var replyContext: ReplyContext? { replyState.context }

    /// `@reply` runs, or ran, with nothing selected, copied or pasted: the shell adds the web page, if it applies
    /// (`pageContextApplies`), where the window in front gave nothing. Not once the window was taken off with ⌫
    /// (`pageOff`): what the user took off never goes back in another form.
    public var replyTakesPage: Bool {
        draftCommand == .reply && selectionInUse == nil && attachment == nil && !replyState.frontRefused
            && !replyState.pageOff && pageContextApplies()
    }

    /// A screenshot's text was read for recognition `id` (`Effect.recognizeText`): the attachment is ready. The AI's
    /// commands keep it to use at the action key (`@translate` on a selection doesn't: the selection wins, as a notice
    /// says); the others get its text pasted into the draft. If the action key was pressed meanwhile, the command runs
    /// now. Nil text, or none in it: a notice. Another recognition's answer does nothing.
    public func recognized(_ text: ScreenText?, id: Int) -> [Effect] { recognized(text, image: nil, id: id) }

    /// `recognized`, with the screenshot made smaller to send (`PromptImage`; nil: none could be made): a question sends
    /// it to an AI that can see it (`aiSeesImages`), its text with it; a screenshot with no text is kept for such an AI.
    /// A follow-up's screenshot (`followUpAttachment`) is read the same way.
    public func recognized(_ text: ScreenText?, image: PromptImage?, id: Int) -> [Effect] {
        if replyState.followUpRecognition == id { return forField(followUpScreenshotRead(text, image: image)) }
        return forField(screenshotRead(text, image: image, id: id))
    }

    /// The screenshot of recognition `id` couldn't be read (`message` says why): the attachment goes, and a request
    /// waiting for it isn't sent. Another recognition's failure does nothing.
    public func recognitionFailed(_ message: String, id: Int) -> [Effect] {
        if replyState.followUpRecognition == id { return forField(followUpRecognitionFailed(message)) }
        guard replyState.recognitionID == id, case .screenshot(.recognizing)? = attachment else { return [] }
        replyState.recognitionID = nil
        replyState.startWhenRead = false
        attachment = nil
        return forField([.notice(message), .updateMarkedText, wantsPanel ? .showPanel : .hidePanel])
    }

    /// A command is picked whose draft a screenshot can be pasted into (not `@tasks` or `@settings`, which take no
    /// text): the shell loads the recognizer ahead of time if the clipboard has an image (`TextRecognizer.prepare`).
    /// Not on "@" alone, which in a chat app is often a mention.
    public var draftTakesScreenshot: Bool {
        guard !isLevelTwo, let command = draftCommand else { return false }
        return command.kind != .agents && command.kind != .settings
    }

    /// Whether the action key waits for the screenshot being read.
    public var readingScreenshot: Bool {
        if case .screenshot(.recognizing)? = attachment { return true }
        return false
    }

    private func screenshotRead(_ text: ScreenText?, image: PromptImage?, id: Int) -> [Effect] {
        guard replyState.recognitionID == id, readingScreenshot else { return [] }
        replyState.recognitionID = nil
        let start = replyState.startWhenRead
        replyState.startWhenRead = false
        replyState.image = asksWithScreenshot ? image : nil
        // No text in it: kept, as an image alone, only for a question to an AI that can see it.
        let text = text ?? (replyState.image != nil && aiSeesImages() ? ScreenText(lines: []) : nil)
        guard let text, !text.text.isEmpty || (replyState.image != nil && aiSeesImages()) else {
            (attachment, replyState.image) = (nil, nil)
            return [.notice(messages.reply.noText), .updateMarkedText, .showPanel]
        }
        var effects: [Effect]
        if !isLevelTwo, draftCommand.map(Self.pastesScreenshot) ?? !asksWithScreenshot {
            // A command without AI, `@agent`, or none (a Translate as You Type draft): the text goes in as clipboard text
            // would.
            attachment = nil
            effects = insertPasted(text.text)
        } else if draftCommand?.kind == .convert, selectionInUse != nil {
            // The selection is what `@improve` and `@translate` work on.
            attachment = nil
            effects = [.notice(messages.reply.screenshotUnused), .showPanel]
        } else {
            attachment = .screenshot(.ready(text))
            effects = [.updateMarkedText, .showPanel]
        }
        // `@agent` waits: what it's given is in its draft now, for the user to see first.
        if start, !isLevelTwo, let command = draftCommand, command != .agent {
            setLevelOnePhase()
            effects += startAction().effects
        }
        return effects
    }

    /// Whether `command` gets a screenshot's text pasted into its draft, as clipboard text, rather than attached: one
    /// without AI, and `@agent`, which can act on what it's given, so it's never given text the user didn't see.
    static func pastesScreenshot(_ command: Command) -> Bool { !command.usesAI || command == .agent }

    /// An image pasted (`pasted`): read on the device (`Effect.recognizeText`), the attachment shown as being read.
    func pasteScreenshot(_ image: Data) -> [Effect] {
        guard image.count <= Self.maxImageBytes else { return [.notice(messages.reply.imageTooLarge)] }
        replyState.counter += 1
        replyState.recognitionID = replyState.counter
        replyState.startWhenRead = false
        replyState.frontAside = nil  // what is pasted wins: never two
        attachment = .screenshot(.recognizing)
        return [.updateMarkedText, .showPanel, .recognizeText(image: image, id: replyState.counter)]
    }

    /// Text pasted into `@reply`: the message replied to (`Attachment.copiedText`), the draft as it was. Nil for every
    /// other command (the text goes into its draft).
    func pasteReplyMessage(_ clipboard: String) -> [Effect]? {
        guard draftCommand == .reply else { return nil }
        // A long one is cut before it is looked at (this runs on the main thread): its end, the latest of it.
        let limit = ReplyContext.Limits.message
        let text = ReplyContext.lastLines(Self.noteText(String(clipboard.suffix(limit * 2))), limit: limit)
        guard !text.isEmpty else { return [.notice(messages.nothingToPaste)] }
        replyState.recognitionID = nil
        replyState.startWhenRead = false
        replyState.frontAside = nil
        attachment = .copiedText(text)
        return [.updateMarkedText, .showPanel]
    }

    /// ⌫ with nothing typed after the command: the attachment goes (a screenshot still being read is forgotten; the window
    /// in front isn't asked for again in this draft). After one @'s magic key, a screenshot goes with the "@", as before.
    func removeAttachment() -> Bool {
        guard attachment != nil, let command = draftCommand, draft == "\(commandTrigger)\(command.name) " else { return false }
        if case .front? = attachment { replyState.pageOff = true }
        attachment = nil
        (replyState.frontID, replyState.frontAside, replyState.frontHeld) = (nil, nil, false)
        replyState.recognitionID = nil
        replyState.startWhenRead = false
        replyState.image = nil
        return true
    }

    /// The screenshot's text for `command` at the action key: the AI's commands' (nil for the others, which had it
    /// pasted, and when there is none).
    func screenshotText(for command: Command) -> String? {
        if case .front? = attachment { return frontText(for: command) }
        guard case let .screenshot(.ready(text))? = attachment, !Self.pastesScreenshot(command) else { return nil }
        return text.text
    }

    /// The action key on `@reply`, or on any command while its screenshot is read (it waits: the command runs once it
    /// is, `recognized`). `@reply` with nothing to reply to and nothing typed says what it needs (unless the page is the
    /// context: `pageContextApplies`); in an app with no AI it's refused, its draft kept. Otherwise its request starts
    /// (`Effect.startCommand(.reply, input: Prompt.replyMessage(context))`); with commands inside what is typed
    /// (`@stock AAPL`), they run first (`Effect.startPlan`), and their outputs go into the intent (`replyContext`). Nil:
    /// the command goes on as usual.
    func startReply(_ command: Command, typed: String) -> Response? {
        if let waiting = waitForFront() { return waiting }
        if readingScreenshot {
            replyState.startWhenRead = true
            return .consumed([.notice(messages.reply.reading), .showPanel])
        }
        guard command == .reply else { return nil }
        var message: String?
        var screen: ScreenText?
        var front: String?
        switch attachment {
        case let .copiedText(text)?: message = text
        case let .screenshot(.ready(text))?: screen = text
        case .front(.ready)?: front = frontText(for: command)
        case .screenshot(.recognizing)?, .front(.reading)?, nil: break
        }
        // Snippets inside what is typed (`@sig`) are put in at once (`innerPlan`): the intent is the text with them.
        let (plan, snippets, codeLeft) = innerPlan(typed)
        let intent = plan.isEmpty ? plan.input(outputs: []) : typed
        var context = ReplyContext.make(intent: intent, selection: selectionInUse, message: message, screen: screen,
                                        window: front, field: readFieldText(), provider: provider, chinese: chineseCharacters)
        if case let .front(.ready(read))? = attachment { (context.yourName, context.followUp) = (read.yourName, read.latestIsYours) }
        if context.isEmpty, !(pageContextApplies() && !replyState.frontRefused) { return .consumed([.notice(messages.reply.hint)]) }
        if let refusal = aiRefusal() { return .consumed([.updateMarkedText, .notice(refusal)]) }
        let built = Prompt.replyMessageWithLayers(context)
        replyState.escapedPrompt = built
        let input = built.text
        replyState.context = context
        let id = beginRequest(command)
        let start: Effect
        if plan.isEmpty {
            refineRequest = .command(command, input: input)
            start = .startCommand(command, input: input, id: id)
        } else {
            // The model saw the commands' outputs, which the composer doesn't have: no refine.
            refineRequest = nil
            start = .startPlan(outer: command, plan: plan, id: id)
        }
        var response = requestStarted(start, commands: [command] + snippets + plan.inner.map(\.command), codeLeft: codeLeft)
        // The window's latest message is the user's own: the panel says the replies follow it up.
        if context.followUp { response.effects.append(.notice(FrontContext.followUp(InterfaceWords(language: messages.language)))) }
        return response
    }

    /// The response to the action key once `start` is the request's effect (`beginRequest`): the panel shows it, each of
    /// `commands` (it and those inside its text) counts as used, and code in the text that wasn't run (`codeLeft`) is said.
    func requestStarted(_ start: Effect, commands: [Command], codeLeft: Bool) -> Response {
        .consumed([start, .updateMarkedText, .showPanel] + commands.map(used) + (codeLeft ? [.notice(messages.codeNotRun)] : []))
    }

    /// The UTF-16 ranges of XML-escaped context layers in `input` when `input` was built by `Prompt` with escaped
    /// layers (`Prompt.replyMessageWithLayers`, `Prompt.withScreenshotWithLayers`, `Prompt.withFrontContextWithLayers`);
    /// empty for raw user input.
    public func escapedLayers(for input: String) -> [NSRange] {
        replyState.escapedPrompt?.text == input ? replyState.escapedPrompt?.escapedLayers ?? [] : []
    }

    /// `@reply`'s rows: "0" what was typed (none when nothing was), "1"–"3" the replies.
    var replyChoices: [Choice] {
        var out: [Choice] = []
        let typed = sentText
        if !typed.isEmpty { out.append(Choice(label: "0", kind: .original, text: typed, isComplete: true)) }
        for (index, line) in result.versions.prefix(ReplyParser.maxReplies).enumerated() {
            out.append(Choice(label: String(index + 1), kind: .answer, text: line.text, isComplete: line.isComplete))
        }
        return out
    }

    /// `@reply`'s highlighted row: the first reply, even before it has come in (nil: not `@reply`).
    func replyHighlight(_ choices: [Choice]) -> Int? {
        guard activeCommand == .reply else { return nil }
        return choices.firstIndex { $0.kind == .answer } ?? (sentText.isEmpty ? 0 : 1)
    }

    /// A reply picked on a selected message goes in after it, on a line of its own (the message stays). Nil otherwise.
    func commitReply(_ choice: Choice) -> [Effect]? {
        guard activeCommand == .reply, choice.kind == .answer, let selected = selection else { return nil }
        return finish(committing: selected.text + "\n" + choice.text, selection: .replaced)
    }

    /// Whether ⌘R asks for three more replies now (`handleReplyKey`): `@reply`'s are up and can be refined (not while
    /// they come in, nor after commands inside what was typed, `@reply … @stock`). The footer offers it only then.
    public var offersMoreReplies: Bool { activeCommand == .reply && canRefine }

    /// ⌘R on `@reply`'s replies: three more (a refine with `moreReplies`); Esc goes back to these. While `@reply`'s panel
    /// is up the key never reaches the app (Mail replies on it, Chrome reloads): when there can't be more yet (still
    /// coming in, or after a plan), it does nothing. Nil: not `@reply`'s, the key acts as usual.
    func handleReplyKey(_ event: KeyEvent) -> Response? {
        let modifiers = event.modifiers.subtracting(.capsLock), primary = Modifiers.kind(modifierRoles.primary)
        guard activeCommand == .reply, isLevelTwo, modifiers == primary,
              event.charactersIgnoringModifiers.lowercased() == "r" else { return nil }
        guard offersMoreReplies else { return .consumed() }
        if let engine, engine.snapshot().isComposing {
            engine.clearComposition()
            refreshEngineState()
        }
        refineText = Self.moreReplies
        return .consumed(runRefine())
    }

    /// What `@reply` and a screenshot in a draft say, in the interface language.
    public struct ReplyMessages: Equatable, Sendable {
        /// `@reply` with nothing to reply to and nothing typed.
        public var hint: String
        /// The action key while the screenshot is read: the command runs once it is.
        public var reading: String
        public var noText: String
        public var unsupported: String
        public var imageTooLarge: String
        public var timedOut: String
        /// The recognizer failed (Vision on every device it tried): the screenshot isn't attached.
        public var unreadable: String
        /// `@improve` / `@translate` with a selection and a screenshot: the selection was used.
        public var screenshotUnused: String
        /// The interface language they're in (`InterfaceWords`), for the ones made with what they say (`renamed`).
        public var language: String

        /// What `problem` means, to say it.
        public func describe(_ problem: ScreenText.Problem) -> String {
            switch problem {
            case .unsupported: return unsupported
            case .noText: return noText
            case .timedOut: return timedOut
            }
        }

        /// What a read that failed with `error` means, to say it: a `ScreenText.Problem` as `describe` says it, any other
        /// error (the recognizer's own) as the screenshot not read and not attached, never the error's text.
        public func describe(failure error: Error) -> String {
            (error as? ScreenText.Problem).map(describe) ?? unreadable
        }

        /// A custom command renamed for a built-in that has its name now (`Config.freeBuiltinNames`): "Your own @reply
        /// is now @myreply: @reply is built in"; when that built-in is off (`Command.off`, not offered), only the rename.
        public func renamed(old: String, new: String) -> String {
            let t = InterfaceWords(language: language)
            let old = old.lowercased()
            guard !Command.off.contains(where: { $0.name == old }) else {
                return t.tr("你自己的 @\(old) 改名为 @\(new)", "Your own @\(old) is now @\(new)")
            }
            return t.tr("你自己的 @\(old) 改名为 @\(new)：@\(old) 现在是内置命令", "Your own @\(old) is now @\(new): @\(old) is built in")
        }

        /// What `@reply` says in `language`, with the keys and the device as `terms` name them.
        public static func make(language: String, terms: PlatformTerms = Platform.current.terms) -> ReplyMessages {
            let t = InterfaceWords(language: language)
            let paste = terms.paste
            return ReplyMessages(
                hint: t.tr("先选中或复制对方的消息，或截图后按 \(paste)；也可以直接写要回什么",
                           "Select or copy their message, or take a screenshot and press \(paste); or write what to reply"),
                reading: terms.device == .mac
                    ? t.tr("正在本机识别截图（第一次较慢）…", "Reading the screenshot on this Mac (slower the first time)…")
                    : t.tr("正在本机识别截图（第一次较慢）…", "Reading the screenshot on this PC (slower the first time)…"),
                noText: t.tr("截图里没有认出文字", "No text found in the screenshot"),
                unsupported: t.tr("这台设备不能识别图片里的文字", "This device can't read text in images"),
                imageTooLarge: t.tr("图片太大：最多 30 MB", "The image is too large: 30 MB at most"),
                timedOut: t.tr("识别截图超时，再试一次", "Reading the screenshot took too long; try again"),
                unreadable: t.tr("截图识别失败，没有附上", "The screenshot couldn't be read, so it isn't attached"),
                screenshotUnused: t.tr("已有选中的文字，截图没有用上", "Text is selected: the screenshot wasn't used"),
                language: language)
        }

        /// Made each time, with the platform's terms as they are then (`Platform.current`): never the key names of the
        /// first use.
        public static var chinese: ReplyMessages { make(language: "zh-Hans") }
        public static var english: ReplyMessages { make(language: "en") }
    }
}

extension Composer.Messages {
    /// `@reply` with nothing to reply to and nothing typed (`ReplyMessages.hint`).
    public var replyHint: String { reply.hint }
    /// A selection and a screenshot: the selection was used (`ReplyMessages.screenshotUnused`).
    public var screenshotUnused: String { reply.screenshotUnused }
}

/// The composer's `@reply` and screenshot state, and the shell's hooks for them (Composer+Reply.swift).
struct ReplyState {
    var attachment: Composer.Attachment?
    /// The recognition the screenshot attached waits for (`Effect.recognizeText`), and the last one's id.
    var recognitionID: Int?
    var counter = 0
    /// The action key was pressed while the screenshot was read: the command runs once it is.
    var startWhenRead = false
    /// What `@reply` was sent with.
    var context: ReplyContext?
    var readFieldText: () -> FieldText? = { nil }
    var pageContextApplies: () -> Bool = { false }
    var provider = Provider.bedrock
    /// The screenshot attached, made smaller to send to an AI that can see it (`PromptImage`), for a question only.
    var image: PromptImage?
    /// A screenshot pasted while a follow-up is typed (`Composer.followUpAttachment`), its image, and the recognition
    /// it waits for.
    var followUp: Composer.Attachment?
    var followUpImage: PromptImage?
    var followUpRecognition: Int?
    /// The follow-up's screenshot as it was sent last: back on the line if that follow-up fails (`popRound`).
    var sentFollowUp: (text: ScreenText, image: PromptImage?)?
    /// The sites (lowercased hosts) of the addresses pasted on the next question's line in this draft's conversation
    /// (`Composer.followUpPasted`): never taken for ones the user typed (`SessionWeb.allowing`), whatever is typed around
    /// them, nor after that follow-up failed and is back on the line (review of 0.7.8: a pasted address was reached).
    /// They go with the conversation (`Composer.resetRefine`).
    var pastedSites: Set<String> = []
    /// Text was pasted on the next question's line since it was last sent (`Composer.followUpPasted`), and on the one
    /// sent last, or it was a saved question asked again (back on the line with it if that follow-up fails:
    /// `Composer.refineFailed`): none of its addresses is taken for typed (`Composer.followUpWeb`), which of its
    /// characters were typed isn't known (review of 0.7.8: "https://" typed, the rest pasted). The line set anew, with
    /// nothing to undo (`dropNextQuestion`, `previousResults`, `resetRefine`, `loadThread`), has nothing pasted on it.
    var linePasted = false
    var sentLinePasted = false
    var seesImages: () -> Bool = { false }
    /// Whether the window in front may be read (`Composer.readsFrontContext`); the read it waits for, and whether it was
    /// asked for (or taken away, or read too slowly) in this draft (`Composer+FrontContext.swift`).
    var readsFront: () -> Bool = { false }
    /// Whether it may not be read only because the field isn't known to be no password field (`Composer.frontFieldUntold`).
    var frontUntold: () -> Bool = { false }
    /// Whether the shell reads windows at all (`Composer.readsWindow`).
    var readsWindow: () -> Bool = { true }
    var frontID: Int?
    var frontDone = false
    /// Reading the window in front was refused for privacy in this draft: `@reply` won't independently retry the page.
    var frontRefused = false
    /// The window taken off with ⌫ in this draft: `@reply` adds no web page in its place (`replyTakesPage`).
    var pageOff = false
    /// The window read while the draft doesn't take it (`Composer.frontInUse`): back on it once it does.
    var frontAside: Composer.Front?
    /// The typing pause waited for (`Composer.Effect.frontPause`) and the text it is for; the text typing paused on, or
    /// the action key was pressed on: a word that ends it points (`Composer.frontPaused`).
    var frontPause: (id: Int, text: String)?
    var frontPaused: String?
    /// Whether the window's chip was on the draft as the panel last showed it: the action key sends it only then
    /// (`Composer.waitForFront`). Whether the action key asked for it, or came while it was read, nothing sent
    /// (`Composer.holdForFront`), and the draft it was pressed on (it is done only on the same), and whether the next key
    /// sending it was said in this draft.
    var frontShown = false
    var frontHeld = false
    var frontHeldOn: Composer.HeldDraft?
    var frontHeldSaid = false
    /// The window read ahead for Ask AI's rows (Composer+AskRows.swift).
    var ahead = Composer.FrontAhead()
    /// The last prompt constructed with explicit XML-escaped context layers, so `Redaction` unescapes only those spans.
    var escapedPrompt: PromptText?

    /// The draft is done: what it had attached goes (the hooks stay).
    mutating func draftEnded() {
        attachment = nil
        frontID = nil
        frontDone = false
        frontRefused = false
        pageOff = false
        frontAside = nil
        (frontPause, frontPaused, frontShown, frontHeld, frontHeldSaid, ahead) = (nil, nil, false, false, false, Composer.FrontAhead())
        recognitionID = nil
        startWhenRead = false
        context = nil
        image = nil
        escapedPrompt = nil
        (pastedSites, linePasted, sentLinePasted) = ([], false, false)
        followUpEnded()
    }

    /// The follow-up's screenshot goes (sent with it, or the conversation ended).
    mutating func followUpEnded() {
        followUp = nil
        followUpImage = nil
        followUpRecognition = nil
        sentFollowUp = nil
    }
}
