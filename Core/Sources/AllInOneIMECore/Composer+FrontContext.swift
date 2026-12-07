import Foundation

// MARK: - The window in front, read for a request that points at it

/// "@ 这个怎么回", "@ 总结这个", "@translate this": a request that points at what is in front of the user (`FrontPointer`)
/// takes the text of the window the field is in (`FrontContext`), read by the shell on request, without copy and paste.
/// It is one more attachment (`Attachment.front`), the third source after the selection and what is pasted (⌃V): the first
/// that exists wins, never two. It is asked for once a draft, as soon as the text typed points at the window, while the user
/// types on (`Effect.readFrontContext`, answered by `frontContextRead`); the panel names it before anything is sent
/// (`SessionText.attachmentHeader`), and the action key waits for it as for a screenshot being read. Only for the AI's
/// commands (`takesFrontContext`) and one @; never with a selection, an attachment, secure input, No AI, the switch off or a
/// field that may not be read (`readsFrontContext`, `Config.agentPageContext`).
///
/// Nothing of the window is sent before the chip that names what was read was shown (0.7.7, revisions 3 and 6). A word
/// that ends the text, which may still be being typed ("this" on the way to "thistle"), points once a typing pause follows
/// it (`Effect.frontPause`, `frontPaused`), so the chip is normally up before the action key; the action key that brings
/// the window itself (asked for now, or back from aside), or comes while "Reading…" shows, sends nothing: the chip names
/// what was read, and the next key sends (`waitForFront`; in one @, that key picks no row unless ↑↓ moved the highlight:
/// `holdOneAtForFront`). A read that took too long isn't asked again in the draft: the next key sends without it (in one
/// @, Ask AI first).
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

    /// Whether the action key waits for the window being read (on the draft, not set aside).
    public var readingFrontContext: Bool { attachment == .front(.reading) }

    /// Whether the action key was pressed and the request waits for the window being read (or the key asked for it, and
    /// nothing was sent): what a read that takes too long says (`FrontContext.timedOut`).
    public var startsWhenFrontRead: Bool { (replyState.startWhenRead || replyState.frontHeld) && readingFrontContext }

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
    /// says so; revision 6); nothing read, the request goes now (in one @, the highlighted row is done, as the key did it),
    /// as the key meant: nothing of the window goes with it. Only on the draft the key was pressed on, though: one edited
    /// since (or one @'s highlight moved) was no key's, and only the notice shows (the fourth review's F1). Another read's
    /// answer does nothing.
    public func frontContextRead(_ context: FrontContext?, id: Int) -> [Effect] {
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
        guard held, replyState.frontHeldOn == heldDraft else { return forField(effects) }
        if !isLevelTwo, draftCommand != nil {
            setLevelOnePhase()
            effects += startAction().effects
        } else if oneAt != nil {
            effects += doHighlightedOneAt(run: replyState.frontHeldRuns)
        }
        return forField(effects)
    }

    /// The read of request `id` failed (`message` says why: it took longer than `FrontContext.timeout`): the attachment
    /// goes, and a request waiting for it isn't sent, as for a screenshot that couldn't be read. It isn't asked for again
    /// in this draft (the same read would take as long, and its thread may still wait on the app or a disk): the next
    /// action key sends the request without it (0.7.7, revision 5); in one @, Ask AI stays first for the draft, as with
    /// the window read, so that the key the notice names asks the AI (revision 6).
    public func frontContextFailed(_ message: String, id: Int) -> [Effect] {
        guard replyState.frontID == id, front == .reading else { return [] }
        replyState.frontID = nil
        (replyState.startWhenRead, replyState.frontHeld) = (false, false)
        replyState.frontTimedOut = true
        setFront(nil, inUse: false)
        return forField([.notice(message), .updateMarkedText, wantsPanel ? .showPanel : .hidePanel])
    }

    /// The pause of `id` (`Effect.frontPause`) is over, the text as it was then: a word that ends it points now, as once a
    /// punctuation mark follows it (the window is asked for, or back on the draft: its chip shows before the action key).
    /// Another pause's end does nothing.
    public func frontPaused(id: Int) -> [Effect] {
        guard let pause = replyState.frontPause, pause.id == id, pause.text == frontRequest, !isLevelTwo else { return [] }
        replyState.frontPause = nil
        replyState.frontPaused = pause.text
        return forField([])
    }

    /// `effects` for a field the draft isn't in (`draftInPanel`): nothing is marked there, so what would show the
    /// marked text again shows the panel. The window in front is asked for here once the draft points at it
    /// (`askFrontIfPointed`).
    func forField(_ effects: [Effect]) -> [Effect] {
        let effects = effects + askFrontIfPointed(after: effects)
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
    /// would point if it ended there ("summarize this"), the window then asked for or back from aside: a new one after
    /// each key (the one before ends unheard); none, and the one waited for forgotten, once that isn't so.
    private func frontPauseEffects() -> [Effect] {
        let text = frontRequest
        guard frontTaken, !text.isEmpty, replyState.frontPaused != text, !pointsAtFront(text, final: false),
              pointsAtFront(text, final: true),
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
    /// sends nothing then nor once it is read (revision 6: `holdWhileReading`). Nil: nothing to wait for (a command that
    /// doesn't take it doesn't wait for it).
    func waitForFront() -> Response? {
        if let held = heldForFront(run: true) { return .consumed(held) }
        guard readingFrontContext else { return nil }
        return .consumed(holdWhileReading(run: true))
    }

    /// The action key, ⏎ or Tab (`run` false) on one @ that first makes its text point at the window, or while it is read
    /// (0.7.7, revisions 5 and 6): no row is picked, the window is asked for (or back from aside) and its chip shows;
    /// once it is read, Ask AI is first (`attachmentPutsAskFirst`), and the next key does the row first then. So "@
    /// summarize this" ⏎ ⏎, and ⏎ while "Reading…" shows then ⏎, ask the AI with the window, as a pause and ⏎ do. A row
    /// the user moved to with ↑↓ is done as chosen (taking the window by its own command's rule). Pinyin still composed is
    /// put in first where the text it gives would point. Nil: the key does the highlighted row.
    func holdOneAtForFront(run: Bool) -> [Effect]? {
        guard draftCommand == nil, let typed = oneAt?.text else { return nil }
        guard !oneAtHighlightMoved else {
            replyState.frontHeld = false
            return nil
        }
        if readingFrontContext { return holdWhileReading(run: run) }
        var effects: [Effect] = []
        if engineState.isComposing, let engine, frontWanted(final: true, text: typed) { effects = convertComposition(engine) }
        return heldForFront(run: run).map { effects + $0 }
    }

    /// What the action key does while the window takes it rather than the request (`waitForFront`, `holdOneAtForFront`):
    /// the window it brings shown, or "Reading…" again while one it brought is read. Nil: the key goes on.
    private func heldForFront(run: Bool) -> [Effect]? {
        if replyState.frontHeld, readingFrontContext { return holdWhileReading(run: run) }
        if frontTaken { replyState.frontPaused = frontRequest }
        followFrontUse(final: true)
        if frontWanted(final: true) { return holdForFront([askFront()], run: run) }
        if !replyState.frontShown, frontOnDraft { return holdForFront([], run: run) }
        return nil
    }

    /// The action key brought the window (`waitForFront`): nothing is sent; its chip shows. Being read, it waits for the
    /// read (`frontHeld`: once read, `frontContextRead` says the next key sends it; nothing read, the request goes, `run`
    /// as the key does the row in one @); read, that is said now (`heldNotice`).
    private func holdForFront(_ ask: [Effect], run: Bool) -> [Effect] {
        replyState.startWhenRead = false
        (replyState.frontHeld, replyState.frontHeldRuns, replyState.frontHeldOn) = (readingFrontContext, run, heldDraft)
        return ask + heldNotice() + [.updateMarkedText, .showPanel]
    }

    /// The action key while "Reading…" shows (revision 6): nothing is sent, no row is picked; once read, the chip names
    /// the window and the next key sends (`frontContextRead`); nothing read, the request goes then (`run`: as the key does
    /// one @'s row).
    private func holdWhileReading(run: Bool) -> [Effect] {
        replyState.startWhenRead = false
        (replyState.frontHeld, replyState.frontHeldRuns, replyState.frontHeldOn) = (true, run, heldDraft)
        return [.notice(FrontContext.reading(InterfaceWords(language: messages.language))), .showPanel]
    }

    /// What a key held for the window is pressed on (`ReplyState.frontHeldOn`): the draft, the pinyin still composed in
    /// it, one @'s text and highlighted row as they are with it.
    struct HeldDraft: Equatable {
        var draft: String
        var composing: String
        var oneAt: String?
        var row: String?
    }

    /// The draft as it is now, as a held key would find it (`HeldDraft`).
    private var heldDraft: HeldDraft {
        let typed = oneAt?.text, rows = typed == nil ? [] : oneAtRows
        let row = rows.indices.contains(oneAtHighlighted) ? rows[oneAtHighlighted].id : nil
        return HeldDraft(draft: draft, composing: engineState.isComposing ? engineState.preedit : "", oneAt: typed, row: row)
    }

    /// "⏎ again to send with it", once a draft, when the chip of a window the action key brought names what was read.
    private func heldNotice() -> [Effect] {
        guard !replyState.frontHeldSaid, case .front(.ready)? = attachment else { return [] }
        replyState.frontHeldSaid = true
        return [.notice(FrontContext.sendAgain(InterfaceWords(language: messages.language)))]
    }

    /// Whether the window is to be asked for now: an AI command's draft (or one @) whose text (`text`, else
    /// `frontRequest`) points at it (`FrontPointer`, `final` at the action key, `paused` as after a typing pause), with no
    /// selection (nor one being read) and nothing attached, not asked for (or taken away, or read too slowly) in this
    /// draft yet; then the switch on, a field that may be read, AI here and no secure input.
    func frontWanted(final: Bool, paused: Bool = false, text: String? = nil) -> Bool {
        // The draft's own state first: this runs on every key (`forField`), the session's hooks only for a draft that points.
        guard !draft.isEmpty, !replyState.frontDone, attachment == nil, selection == nil, !selectionPending, !isLevelTwo,
              voice == .off, frontTaken else { return false }
        let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? frontRequest
        guard !text.isEmpty, pointsAtFront(text, final: final || paused) else { return false }
        return readsFrontContext() && aiAllowed() && !secureInputActive()
    }

    /// Whether `text` points at the window: a word that ends it counts at the action key (`final`), or once typing paused
    /// on this very text (`frontPaused`).
    private func pointsAtFront(_ text: String, final: Bool) -> Bool {
        FrontPointer.points(at: text, final: final || replyState.frontPaused == text, converts: draftCommand?.kind == .convert)
    }

    /// Whether the draft takes the window at all: one @ (the row picked decides), or a command that does
    /// (`takesFrontContext`).
    var frontTaken: Bool {
        // The one gate of the window in front (`Features.frontContext`): off, no draft takes it, so no pointer is looked
        // for, no read is asked for or waited for, no chip shows and the keys and one @'s rows are as in 0.7.6.
        guard Features.frontContext else { return false }
        guard let command = draftCommand else { return oneAt != nil }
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
        guard let current = front else { return false }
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
    func typedBesideFront(_ typed: String, saved: Bool = false) -> String {
        if saved {
            replyState.frontDone = true
            setFront(nil, inUse: false)
        }
        followFrontUse(final: true)
        guard case .front(.ready)? = attachment else { return typed }
        if draftCommand?.kind == .convert { return FrontPointer.remainder(typed) }
        return FrontPointer.isOnlyPointer(typed) ? "" : typed
    }

    /// `input` with what is attached as what it's about: the window's text (`Prompt.withFrontContext`), else a screenshot's
    /// (`text`, `Prompt.withScreenshot`).
    func withAttached(_ input: String, _ text: String) -> String {
        guard case let .front(.ready(front))? = attachment else { return Prompt.withScreenshot(input, text) }
        return Prompt.withFrontContext(input, front, limit: FrontContext.limit(provider))
    }

    /// The window's text for `command` at the action key (nil: none attached, or the command doesn't take it).
    func frontText(for command: Command) -> String? {
        guard case let .front(.ready(front))? = attachment, Self.takesFrontContext(command) else { return nil }
        return front.text(limit: FrontContext.limit(provider))
    }

    /// One @'s rows put Ask AI first: a screenshot or a message attached, or the window read (never while it is read: the
    /// first row doesn't change under the user's fingers then), or its read timed out in this draft (revision 6: the
    /// notice's "⏎ sends without it" asks the AI).
    var attachmentPutsAskFirst: Bool {
        switch attachment {
        case nil: return replyState.frontTimedOut
        case .front(.reading)?: return false
        case .screenshot?, .copiedText?, .front(.ready)?: return true
        }
    }
}
