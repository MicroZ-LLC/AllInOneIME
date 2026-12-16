import Foundation

// MARK: - The window in front, read for a request that points at it

/// "@translate 这个", "@improve 上面的": a command that works on a text, typed with a request that points at what is in
/// front of the user (`FrontPointer`; `@reply` always), takes the text of the window the field is in (`FrontContext`), read by
/// the shell on request, without copy and paste. It is one more attachment (`Attachment.front`), the third source after the
/// selection and what is pasted (⌃V): the first that exists wins, never two. It is asked for once a draft, as soon as the
/// text typed points at the window, while the user types on (`Effect.readFrontContext`, answered by `frontContextRead`); the
/// panel names it before anything is sent (`SessionText.attachmentHeader`), and the action key waits for it as for a
/// screenshot being read. Only for the AI's commands (`takesFrontContext`) but `@question`; never with a selection, an
/// attachment, secure input, No AI, the switch off or a field that may not be read (`readsFrontContext`,
/// `Config.agentPageContext`). A request typed after @ or `@question` offers the window as a row of its own instead, read
/// before the choice (Composer+AskRows.swift, 0.7.8, revision 10); the reads, pauses and answers of both come through here.
///
/// Nothing of the window is sent before the chip that names what was read was shown (0.7.7, revisions 3 and 6). A word
/// that ends the text, which may still be being typed ("this" on the way to "thistle"), points once a typing pause follows
/// it (`Effect.frontPause`, `frontPaused`), so the chip is normally up before the action key; the action key that brings
/// the window itself (asked for now, or back from aside), or comes while "Reading…" shows, sends nothing: the chip names
/// what was read, and the next key sends (`waitForFront`). A read that took too long isn't asked again in the draft: the
/// next key sends without it.
///
/// The rule is run again after every change: while the text doesn't point at the window ("这个" on the way to "这个方案",
/// "esto" to "estoy"), the window is set aside, never sent, and back once it points again (`followFrontUse`); nothing typed
/// yet keeps it on, so that ⌫ there takes it off as it does a screenshot (and it doesn't come back in that draft). As a
/// screenshot's text: the request only the pointer ("@question 这个"), it is the text the question is about; with more,
/// context (`Prompt.withFrontContext`); for `@translate` and `@improve`, the text worked on, and what else is typed their
/// instruction ("@translate 上面的，翻成日语": `FrontPointer.remainder`).
extension Composer {
    /// The window's text being read, or read.
    public enum Front: Equatable, Sendable {
        case reading
        case ready(FrontContext)
    }

    /// Whether the window in front may be read for a request that points at it (set by the session: `Config.agentPageContext`,
    /// a field that may be read and whose text doesn't stay here); a composer on its own reads none.
    public var readsFrontContext: () -> Bool {
        get { replyState.readsFront }
        set { replyState.readsFront = newValue }
    }

    /// Whether the window may not be read only because the field isn't known to be no password field (set by the
    /// session: not told yet, or the shell couldn't tell; never a password field, the switch off or no permission). The
    /// action key on a draft that points at the window asks for it anyway (`heldForFront`): the session refuses it, and
    /// the refusal says nothing is readable here, rather than the request going on without a word.
    public var frontFieldUntold: () -> Bool {
        get { replyState.frontUntold }
        set { replyState.frontUntold = newValue }
    }

    /// Whether the action key waits for the window being read (on the draft, not set aside).
    public var readingFrontContext: Bool { attachment == .front(.reading) }

    /// Whether the action key was pressed and the request waits for the window being read (or the key asked for it, and
    /// nothing was sent; or Ask AI with what's in front was picked before its read was in, the key held for it): what a
    /// command's read that takes too long says (`FrontContext.timedOut`).
    public var startsWhenFrontRead: Bool {
        (replyState.startWhenRead || replyState.frontHeld) && readingFrontContext || replyState.ahead.picked != nil
    }

    /// Whether `command` takes the window's text: the AI's commands typed through @ (`@question`, `@reply`, `@translate`,
    /// `@improve`, a prompt command, a prompt plugin); not `@agent` (it takes the page itself), `@note`, `@reminder`, a
    /// program, a script.
    public static func takesFrontContext(_ command: Command) -> Bool {
        (command.kind == .generate || command.kind == .convert) && command.script == nil && command != .agent
    }

    /// The window read for request `id` (`Effect.readFrontContext`): the attachment is ready, the panel names it (set aside
    /// if the text doesn't point at it now). Nil (or nothing in it): nothing readable here, no attachment, a notice once (a
    /// screenshot pasted is the way then). If the action key was pressed for it (`frontHeld`: it asked for it, or came
    /// while "Reading…" showed), nothing is sent now: the chip names what was read, and the next key sends (`heldNotice`
    /// says so; revision 6); nothing read, the request goes now, as the key meant: nothing of the window goes with it. Only
    /// on the draft the key was pressed on, though: one edited since was no key's, and only the notice shows (the fourth
    /// review's F1). A read for Ask AI's rows goes to them (`aheadRead`); another read's answer does nothing.
    public func frontContextRead(_ context: FrontContext?, id: Int) -> [Effect] {
        if let ahead = aheadRead(context, id: id) { return ahead }
        guard replyState.frontID == id, front == .reading else { return [] }
        replyState.frontID = nil
        let held = replyState.frontHeld
        (replyState.startWhenRead, replyState.frontHeld) = (false, false)
        var effects: [Effect] = [.updateMarkedText, .showPanel]
        if let context, !context.isEmpty {
            setFront(.ready(context), inUse: frontInUse(final: false))
            if held { effects = heldNotice() + effects }
            return forField(effects)
        }
        setFront(nil, inUse: false)
        effects.insert(.notice(FrontContext.nothingReadable(InterfaceWords(language: messages.language))), at: 0)
        guard held, replyState.frontHeldOn == heldDraft, !isLevelTwo, draftCommand != nil else { return forField(effects) }
        setLevelOnePhase()
        return forField(effects + startAction().effects)
    }

    /// The window read for request `id` was refused for privacy (`FrontContextRefusal`): no attachment, and a `@reply`
    /// draft won't independently retry reading the browser page (`replyState.frontRefused`). In a confirmed password
    /// field (or while secure input is active), a held action key does not auto-send typed text to AI.
    public func frontContextRefused(_ refusal: FrontContextRefusal, id: Int) -> [Effect] {
        // Ask AI's rows' read refused is the draft's refusal too: no later path reads the window or the page in its place.
        if replyState.ahead.reading?.id == id { replyState.frontRefused = true }
        if let ahead = aheadRead(nil, id: id) { return ahead }
        guard replyState.frontID == id, front == .reading else { return [] }
        replyState.frontID = nil
        replyState.frontRefused = true
        let held = replyState.frontHeld
        (replyState.startWhenRead, replyState.frontHeld) = (false, false)
        setFront(nil, inUse: false)
        var effects: [Effect] = [.updateMarkedText, .showPanel]
        if refusal == .passwordField || secureInputActive() {
            if held { effects.insert(.notice(messages.secureInputCommand), at: 0) }
            return forField(effects)
        }
        effects.insert(.notice(FrontContext.nothingReadable(InterfaceWords(language: messages.language))), at: 0)
        guard held, replyState.frontHeldOn == heldDraft, !isLevelTwo, draftCommand != nil else { return forField(effects) }
        setLevelOnePhase()
        return forField(effects + startAction().effects)
    }

    /// The read of request `id` failed (`message` says why: it took longer than `FrontContext.timeout`): the attachment
    /// goes, and a request waiting for it isn't sent, as for a screenshot that couldn't be read. It isn't asked for again
    /// in this draft (the same read would take as long, and its thread may still wait on the app or a disk): the next
    /// action key sends the request without it (0.7.7, revision 5). Ask AI's rows: nothing readable (`aheadFailed`).
    public func frontContextFailed(_ message: String, id: Int) -> [Effect] {
        if let ahead = aheadFailed(id: id) { return ahead }
        guard replyState.frontID == id, front == .reading else { return [] }
        replyState.frontID = nil
        (replyState.startWhenRead, replyState.frontHeld) = (false, false)
        setFront(nil, inUse: false)
        return forField([.notice(message), .updateMarkedText, wantsPanel ? .showPanel : .hidePanel])
    }

    /// The pause of `id` (`Effect.frontPause`) is over, the text as it was then: a word that ends it points now, as once a
    /// punctuation mark follows it (the window is asked for, or back on the draft: its chip shows before the action key).
    /// Ask AI's rows' pause: `aheadPaused`; their read's end of standing: `aheadStale`. Another pause's end does nothing.
    public func frontPaused(id: Int) -> [Effect] {
        if let ahead = aheadPaused(id: id) ?? aheadStale(id: id) { return ahead }
        guard let pause = replyState.frontPause, pause.id == id, pause.text == frontRequest, !isLevelTwo else { return [] }
        replyState.frontPause = nil
        replyState.frontPaused = pause.text
        return forField([])
    }

    /// `effects` for a field the draft isn't in (`draftInPanel`): nothing is marked there, so what would show the
    /// marked text again shows the panel. The window in front is asked for here once the draft points at it
    /// (`askFrontIfPointed`), or, for Ask AI's rows, once typing pauses (`aheadEffects`).
    func forField(_ effects: [Effect]) -> [Effect] {
        let effects = effects + askFrontIfPointed(after: effects) + aheadEffects()
        guard draftInPanel, effects.contains(.updateMarkedText) else { return effects }
        let panel = effects.contains(.showPanel) || effects.contains(.hidePanel)
        return effects.filter { $0 != .updateMarkedText } + (panel ? [] : [.showPanel])
    }

    /// What `forField` adds to `effects`: the window on the draft or set aside as its text now has it (`followFrontUse`),
    /// then asked for, once, when the draft points at it now (`frontWanted`), or a pause waited for when a word that ends
    /// it would (`frontPauseEffects`). Whether its chip is on the draft as the panel shows it now is kept (`frontShown`): the
    /// action key sends it only then (`waitForFront`).
    func askFrontIfPointed(after effects: [Effect]) -> [Effect] {
        defer { replyState.frontShown = frontOnDraft }
        guard !draft.isEmpty, !isLevelTwo else {
            replyState.frontPause = nil
            return []
        }
        let final = replyState.startWhenRead  // the action key was pressed: the text is as it is sent
        let panel: [Effect] = effects.contains(.showPanel) || effects.contains(.hidePanel) ? [] : [.showPanel]
        let moved = followFrontUse(final: final)
        guard frontWanted(final: final) else { return frontPauseEffects() + (moved ? panel : []) }
        replyState.frontPause = nil
        return [askFront()] + panel
    }

    /// The pause waited for (`Effect.frontPause`) while the request ends with a word that may still be being typed and
    /// would point if it ended there ("summarize this"), or `@reply` has nothing typed after it (so that one action key
    /// sends it with the window), the window then asked for or back from aside: a new one after each key (the one before
    /// ends unheard); none, and the one waited for forgotten, once that isn't so.
    private func frontPauseEffects() -> [Effect] {
        let text = frontRequest
        let bareReply = text.isEmpty && draftCommand == .reply
        guard frontTaken, replyState.frontPaused != text,
              bareReply || !text.isEmpty && !pointsAtFront(text, final: false) && pointsAtFront(text, final: true),
              replyState.frontAside != nil || frontWanted(final: false, paused: true) else {
            replyState.frontPause = nil
            return []
        }
        replyState.counter += 1
        replyState.frontPause = (replyState.counter, text)
        return [.frontPause(id: replyState.counter)]
    }

    /// The action key on a draft that takes the window: a word that ends its text counts now (`frontPaused`). The window
    /// goes only once the chip that names what was read was on the draft before the key (`frontShown`): one the key brings
    /// (asked for now, the key having made the text point, or back from aside) is shown, nothing is sent, and the next key
    /// sends (`holdForFront`) once the chip names what was read; a key while the window is read, whoever asked for it,
    /// sends nothing then nor once it is read (revision 6: `holdWhileReading`). `@question` with the row with what's in
    /// front chosen waits for its read, and sends then (`waitForAhead`). Nil: nothing to wait for (a command that doesn't
    /// take it doesn't wait for it).
    func waitForFront() -> Response? {
        if let ahead = waitForAhead() { return .consumed(ahead) }
        if let held = heldForFront() { return .consumed(held) }
        guard readingFrontContext else { return nil }
        return .consumed(holdWhileReading())
    }

    /// What the action key does while the window takes it rather than the request (`waitForFront`): the window it brings
    /// shown, or "Reading…" again while one it brought is read. Nil: the key goes on.
    private func heldForFront() -> [Effect]? {
        guard frontTaken else { return nil }
        if replyState.frontHeld, readingFrontContext { return holdWhileReading() }
        if frontTaken { replyState.frontPaused = frontRequest }
        followFrontUse(final: true)
        if frontWanted(final: true) || frontWanted(final: true, untold: true) { return holdForFront([askFront()]) }
        if !replyState.frontShown, frontOnDraft { return holdForFront([]) }
        return nil
    }

    /// The action key brought the window (`waitForFront`): nothing is sent; its chip shows. Being read, it waits for the
    /// read (`frontHeld`: once read, `frontContextRead` says the next key sends it; nothing read, the request goes); read,
    /// that is said now (`heldNotice`).
    private func holdForFront(_ ask: [Effect]) -> [Effect] {
        replyState.startWhenRead = false
        (replyState.frontHeld, replyState.frontHeldOn) = (readingFrontContext, heldDraft)
        return ask + heldNotice() + [.updateMarkedText, .showPanel]
    }

    /// The action key while "Reading…" shows (revision 6): nothing is sent; once read, the chip names the window and the
    /// next key sends (`frontContextRead`); nothing read, the request goes then.
    private func holdWhileReading() -> [Effect] {
        replyState.startWhenRead = false
        (replyState.frontHeld, replyState.frontHeldOn) = (true, heldDraft)
        return [.notice(FrontContext.reading(InterfaceWords(language: messages.language))), .showPanel]
    }

    /// What a key held for the window is pressed on (`ReplyState.frontHeldOn`, `FrontAhead.picked`): the draft, the pinyin
    /// still composed in it, one @'s text and the row highlighted (one @'s, `@question`'s) as they are with it, and, for
    /// Ask AI's rows, the app in front (R10.3: another app there drops the key).
    struct HeldDraft: Equatable {
        var draft: String
        var composing: String
        var oneAt: String?
        var row: String?
        var app: String?
    }

    /// The draft as it is now, as a held key would find it (`HeldDraft`).
    private var heldDraft: HeldDraft {
        HeldDraft(draft: draft, composing: engineState.isComposing ? engineState.preedit : "", oneAt: nil, row: nil)
    }

    /// "⏎ again to send with it", once a draft, when the chip of a window the action key brought names what was read.
    private func heldNotice() -> [Effect] {
        guard !replyState.frontHeldSaid, case .front(.ready)? = attachment else { return [] }
        replyState.frontHeldSaid = true
        return [.notice(FrontContext.sendAgain(InterfaceWords(language: messages.language)))]
    }

    /// Whether the window is to be asked for now: an AI command's draft (not `@question`'s) whose text (`text`, else
    /// `frontRequest`) points at it (`FrontPointer`, `final` at the action key, `paused` as after a typing pause), with no
    /// selection (nor one being read) and nothing attached, not asked for (or taken away, or read too slowly, or refused)
    /// in this draft yet; then the switch on, a field that may be read (`untold`: one only not known to be no password
    /// field, `frontFieldUntold`), AI here and no secure input.
    func frontWanted(final: Bool, paused: Bool = false, text: String? = nil, untold: Bool = false) -> Bool {
        // The draft's own state first: this runs on every key (`forField`), the session's hooks only for a draft that points.
        guard !draft.isEmpty, !replyState.frontDone, !replyState.frontRefused, attachment == nil, selection == nil,
              !selectionPending, !isLevelTwo, voice == .off, frontTaken else { return false }
        let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? frontRequest
        // `@reply` with nothing typed asks for it once typing pauses after it, or at the action key: what it answers
        // (`pointsAtFront`).
        let replyPaused = paused || replyState.frontPaused == text
        guard !text.isEmpty || (final || replyPaused) && draftCommand == .reply,
              pointsAtFront(text, final: final || paused) else { return false }
        return (untold ? frontFieldUntold() : readsFrontContext()) && aiAllowed() && !secureInputActive()
    }

    /// Whether `text` points at the window: a word that ends it counts at the action key (`final`), or once typing paused
    /// on this very text (`frontPaused`). `@reply`'s always does: the window is the message it answers, and what is typed
    /// says how to reply ("@reply 婉拒"; the owner, 2026-12-14).
    private func pointsAtFront(_ text: String, final: Bool) -> Bool {
        draftCommand == .reply
            || FrontPointer.points(at: text, final: final || replyState.frontPaused == text, converts: draftCommand?.kind == .convert)
    }

    /// Whether the draft takes the window by the pointer's rule: a command that does (`takesFrontContext`), but `@question`,
    /// whose request offers it as a row of its own, as one @'s (Composer+AskRows.swift).
    var frontTaken: Bool {
        // The one gate of the window in front (`Features.frontContext`): off, no draft takes it, so no pointer is looked
        // for, no read is asked for or waited for, no chip shows and the keys and one @'s rows are as in 0.7.6.
        guard Features.frontContext else { return false }
        guard let command = draftCommand, command != .question else { return false }
        return Self.takesFrontContext(command)
    }

    /// Whether the window goes with the draft now: it takes it, and its text points at it (`final`: at the action key), or
    /// nothing is typed yet.
    func frontInUse(final: Bool) -> Bool {
        guard frontTaken else { return false }
        let text = frontRequest
        return text.isEmpty || pointsAtFront(text, final: final)
    }

    /// What the request is: the text after the command, or after the magic key (one @).
    var frontRequest: String {
        let text = draftCommand == nil ? String(draft.dropFirst(commandTrigger.count)) : sentText
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether the window's chip is on the draft (being read, or read).
    var frontOnDraft: Bool {
        if case .front? = attachment { return true }
        return false
    }

    /// The window being read or read, attached or set aside (nil: none).
    var front: Front? {
        if case let .front(front)? = attachment { return front }
        return replyState.frontAside
    }

    /// The window, `value`, attached (`inUse`) or set aside; nil: none.
    private func setFront(_ value: Front?, inUse: Bool) {
        replyState.frontAside = nil
        if case .front? = attachment { attachment = nil }
        guard let value else { return }
        if inUse { attachment = .front(value) } else { replyState.frontAside = value }
    }

    /// The window on the draft while its text points at it, set aside while it doesn't, back once it does again. Whether
    /// it moved.
    @discardableResult
    func followFrontUse(final: Bool) -> Bool {
        guard frontTaken, let current = front else { return false }
        var attached = false
        if case .front? = attachment { attached = true } else if attachment != nil { return false }
        let use = frontInUse(final: final)
        guard use != attached else { return false }
        setFront(current, inUse: use)
        return true
    }

    /// The read asked for: its id, the attachment shown as being read; once a draft.
    private func askFront() -> Effect {
        replyState.counter += 1
        replyState.frontID = replyState.counter
        replyState.frontDone = true
        replyState.startWhenRead = false
        attachment = .front(.reading)
        return .readFrontContext(id: replyState.counter)
    }

    /// What is typed after the command, as the request takes it at the action key (the window on the draft as the text
    /// now has it, `followFrontUse`): all of it beside the window, but nothing when it is only the pointer (the window's text
    /// is then what is asked about: `FrontPointer.isOnlyPointer`); for `@translate` and `@improve`, whose text the window's
    /// is, what is left once the pointer goes, their instruction (`FrontPointer.remainder`: "上面的，翻成日语" → "翻成日语").
    /// A saved question asked again (`saved`, ⌘R) was typed about another window: it never takes this one (revision 5).
    /// `@question` with the row with what's in front chosen takes the window read for it (`attachAheadIfChosen`).
    func typedBesideFront(_ typed: String, saved: Bool = false) -> String {
        if saved {
            (replyState.frontDone, replyState.ahead.done) = (true, true)
            setFront(nil, inUse: false)
        }
        attachAheadIfChosen()
        followFrontUse(final: true)
        guard case .front(.ready)? = attachment else { return typed }
        if draftCommand?.kind == .convert { return FrontPointer.remainder(typed) }
        return FrontPointer.isOnlyPointer(typed) ? "" : typed
    }

    /// `input` with what is attached as what it's about: the window's text (`Prompt.withFrontContext`), else a screenshot's
    /// (`text`, `Prompt.withScreenshot`).
    func withAttached(_ input: String, _ text: String) -> String {
        let built: PromptText
        if case let .front(.ready(front))? = attachment {
            built = Prompt.withFrontContextWithLayers(input, front, limit: FrontContext.limit(provider))
        } else {
            built = Prompt.withScreenshotWithLayers(input, text)
        }
        replyState.escapedPrompt = built
        return built.text
    }

    /// Who the user is in the window (`FrontContext.yourName`) where its text is what `@translate` or `@improve` works on
    /// ("@translate 这个"): their request's instructions say it (`Converter.told`), its text being what is rewritten. Empty
    /// otherwise: a request that takes the window as context says it with it (`Prompt.withFrontContext`, `@reply`'s).
    public var yourNameForText: String {
        guard activeCommand?.kind == .convert, case let .front(.ready(front))? = attachment else { return "" }
        return front.yourName
    }

    /// The window's text for `command` at the action key (nil: none attached, or the command doesn't take it).
    func frontText(for command: Command) -> String? {
        guard case let .front(.ready(front))? = attachment, Self.takesFrontContext(command) else { return nil }
        return front.text(limit: FrontContext.limit(provider))
    }

    /// One @'s rows put Ask AI first: a screenshot or a message attached (one @ takes the window only as Ask AI with what's
    /// in front picked: Composer+AskRows.swift, whose rows keep their order whatever the read answered).
    var attachmentPutsAskFirst: Bool {
        switch attachment {
        case nil, .front?: return false
        case .screenshot?, .copiedText?: return true
        }
    }
}
