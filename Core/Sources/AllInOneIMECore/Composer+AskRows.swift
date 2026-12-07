import Foundation

// MARK: - Ask AI's two rows: what was typed, or with what is in front

/// Wherever a typed request offers Ask AI (one @'s text, `@question`'s), the window the field is in (`FrontContext`) is
/// read on the device once typing pauses (`Effect.frontPause`, then `Effect.readFrontContext`: once a pause, one read at a
/// time), and the list offers two rows next to each other: "Ask AI", which sends what was typed, and "Ask AI · with what's
/// in front" (`OneAt.Action.askFront`), whose comment names what would go (`FrontContext.chip`). The user chooses (0.7.7,
/// revision 8). In one @ Ask AI keeps its place (`OneAt.actions`) and the other comes right after it; where the text
/// points at what is in front (`FrontPointer`), the other leads the list, Ask AI next. A row picked sends at once. A read
/// stands for the window for `aheadFor` seconds in the same app, whatever is typed meanwhile (`aheadFresh`):
/// reading wakes an app's tree (Chromium's), so a draft reads at most once in that time, and the action key reads again
/// only once it is older. The row with what's in front, picked with no such read ("Reading…"), waits for the read and
/// sends then, never once the text was edited or the highlight moved after the pick. Nothing read leaves the device
/// unless that row is picked. Never with a selection or an attachment (they are the context), secure input, No AI, the
/// switch off or a field that may not be read (`readsFrontContext`). Nothing readable (an empty window, WeChat) or a read
/// too slow: only the plain row for the rest of the draft, and, where the text points, the hint to paste a screenshot (a
/// read too slow where the row led or was picked: Ask AI first, as the notice's key sends it). `@translate`, `@improve`,
/// `@reply` and prompt commands keep the pointer's rule and its chip (Composer+FrontContext.swift).
extension Composer {
    /// The window read ahead for Ask AI's rows, in a draft (`ReplyState.ahead`).
    struct FrontAhead {
        /// The typing pause waited for, and the text it is for.
        var pause: (id: Int, text: String)?
        /// The read under way: the text and the app it was asked for in.
        var reading: (id: Int, text: String, app: String?)?
        /// The last read: what the row sends (`aheadFresh`).
        var read: AheadRead?
        /// Nothing readable here, or a read too slow, in this draft, or the draft taken by another row (one @'s) or asked
        /// again from a saved question: no row, no read, for the rest of it.
        var unreadable = false
        var timedOut = false
        var done = false
        /// The read was too slow where the row with what's in front led or was picked: Ask AI first for the rest of the
        /// draft (`attachmentPutsAskFirst`), the key the notice names sending without it.
        var askFirst = false
        /// The hint to paste a screenshot was said in this draft.
        var hinted = false
        /// The text typing paused on, or the action key was pressed on: a pointer that ends it counts (`FrontPointer`).
        var paused: String?
        /// `aheadPointed` worked out for a text (and whether a pointer ending it counted): the rows ask for it many times
        /// a key, and the word lists' rule takes a while.
        var pointed: (text: String, final: Bool, points: Bool)?
        /// `@question`'s row moved to with ↑↓, and the draft it was moved on.
        var choice: (id: String, draft: String)?
        /// The row with what's in front picked before its read was in: the draft it was picked on (it is sent only on it).
        var picked: HeldDraft?
    }

    /// A read in: the window, the text and the app it was asked for in, and when it came in.
    struct AheadRead {
        var context: FrontContext
        var text: String
        var app: String?
        var at: Date
    }

    /// The request as it goes, the pinyin composed as its highlighted candidate: one @'s text, `@question`'s.
    var askText: String {
        if let typed = oneAt?.text { return typed.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard draftCommand == .question else { return "" }
        let state = engineState
        guard state.isComposing, state.candidates.indices.contains(state.highlighted) else { return frontRequest }
        return (frontRequest + state.candidates[state.highlighted].text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether the shell reads windows at all (set by the session: `SessionServices.frontContext` isn't nil); where it
    /// doesn't (a platform without a reader), Ask AI with what's in front is never listed: nothing would be readable. A
    /// composer on its own: yes (`readsFrontContext` decides).
    public var readsWindow: () -> Bool {
        get { replyState.readsWindow }
        set { replyState.readsWindow = newValue }
    }

    /// Whether the draft is a request that may take the window: one @'s text (not letters that start a command's name,
    /// `@tr`: a name being typed) or `@question`'s, nothing selected (nor being read) and nothing attached; AI here, no
    /// secure input, the switch on, a field that may be read, and a shell that reads windows (`readsWindow`).
    var asksAhead: Bool {
        guard !isLevelTwo, voice == .off, selection == nil, !selectionPending, attachment == nil else { return false }
        if let typed = oneAt {
            guard typed.letters.map({ matches(for: $0).isEmpty }) ?? true else { return false }
        } else if draftCommand != .question {
            return false
        }
        return !askText.isEmpty && aiAllowed() && !secureInputActive() && readsFrontContext() && readsWindow()
    }

    /// Whether the row with what's in front is listed: the draft may take the window, and it wasn't found unreadable (or
    /// too slow) in this draft.
    var offersAhead: Bool {
        let ahead = replyState.ahead
        return !ahead.unreadable && !ahead.timedOut && !ahead.done && asksAhead
    }

    /// Whether the text points at what is in front (`FrontPointer`): the row with what's in front leads then. Worked out
    /// once for a text (`FrontAhead.pointed`).
    var aheadPointed: Bool {
        let text = askText, final = replyState.ahead.paused == text
        guard !text.isEmpty else { return false }
        if let known = replyState.ahead.pointed, known.text == text, known.final == final { return known.points }
        let points = FrontPointer.points(at: text, final: final)
        replyState.ahead.pointed = (text, final, points)
        return points
    }

    /// What the row with what's in front names now: the window as last read, what goes with it (read again first once it
    /// is older than `aheadFor`: `aheadFresh`). Nil: being read, or not read yet in this draft ("Reading…").
    public var aheadContext: FrontContext? {
        guard replyState.ahead.picked == nil, replyState.ahead.reading == nil else { return nil }
        return replyState.ahead.read?.context
    }

    /// How long a read stands for the window in a draft, whatever is typed meanwhile: no read again before, and the action
    /// key sends with it (0.7.7: a read wakes Chromium's page tree and lets it go again, a cost the owner bounded).
    static let aheadFor: TimeInterval = 10

    /// Whether the last read stands for the window now: in at most `aheadFor` seconds ago, asked for in this app. In this
    /// window too: a draft never moves to another field (it leaves with its field, or is kept for that very one:
    /// InputSession+KeptDraft.swift), and its end forgets the read (`ReplyState.draftEnded`).
    var aheadFresh: Bool {
        guard let read = replyState.ahead.read else { return false }
        return read.app == appInUse() && now().timeIntervalSince(read.at) < Self.aheadFor
    }

    // MARK: Reading

    /// What `forField` adds after every change: a pause waited for once the request's text is one no read or pause is for
    /// yet (a new one each time it changes; the one before ends unheard), and the hint once the text points where nothing
    /// is readable. Nothing while the draft may not take the window, or Ask AI isn't listed (a command's name being typed).
    func aheadEffects() -> [Effect] {
        guard asksAhead, oneAt == nil || oneAtRows.contains(.write(.question)) || oneAtRows.contains(.askFront) else {
            replyState.ahead.pause = nil
            return []
        }
        let ahead = replyState.ahead, text = askText
        if ahead.unreadable || ahead.timedOut || ahead.done { return aheadHint() }
        guard ahead.read?.text != text, ahead.reading?.text != text, ahead.pause?.text != text, ahead.paused != text else {
            return []
        }
        replyState.counter += 1
        replyState.ahead.pause = (replyState.counter, text)
        return [.frontPause(id: replyState.counter)]
    }

    /// The pause `id` is over (nil: not one of these): a pointer that ends the text counts now (the row with what's in
    /// front leads), and the window is read, unless a read is under way or one stands for it (`aheadFresh`).
    func aheadPaused(id: Int) -> [Effect]? {
        guard let pause = replyState.ahead.pause, pause.id == id else { return nil }
        replyState.ahead.pause = nil
        guard pause.text == askText, offersAhead else { return [] }
        replyState.ahead.paused = pause.text
        guard replyState.ahead.reading == nil, !aheadFresh else { return forField([.showPanel]) }
        return forField([askAhead(), .showPanel])
    }

    /// The read asked for, in the app as it is now.
    private func askAhead() -> Effect {
        replyState.counter += 1
        replyState.ahead.reading = (replyState.counter, askText, appInUse())
        return .readFrontContext(id: replyState.counter)
    }

    /// The read `id` answered (nil: not one of these). Read: the row names it, and a pick waiting for it on this very
    /// draft sends now (one asked for in another app than the one in front now is read again first). Nothing readable:
    /// the row goes for the draft, a pick waiting sends nothing, and where the text points the hint says how (a
    /// screenshot, pasted).
    func aheadRead(_ context: FrontContext?, id: Int) -> [Effect]? {
        guard let reading = replyState.ahead.reading, reading.id == id else { return nil }
        replyState.ahead.reading = nil
        guard let context, !context.isEmpty else {
            let picked = replyState.ahead.picked != nil
            (replyState.ahead.unreadable, replyState.ahead.read, replyState.ahead.picked) = (true, nil, nil)
            return forField(aheadHint(picked: picked) + [.showPanel])
        }
        replyState.ahead.read = AheadRead(context: context, text: reading.text, app: reading.app, at: now())
        guard let picked = replyState.ahead.picked else { return forField([.showPanel]) }
        guard picked == aheadDraft else {
            replyState.ahead.picked = nil
            return forField([.showPanel])
        }
        return forField(aheadFresh ? sendAhead() : [askAhead(), .showPanel])
    }

    /// The read `id` took too long (nil: not one of these; `message` says so, and whether a pick was waiting): the row goes
    /// for the draft, a pick waiting sends nothing, and Ask AI's row sends what was typed: first for the rest of the draft
    /// where the row with what's in front led or was picked (`askFirst`), as before revision 8 the window's did.
    func aheadFailed(_ message: String, id: Int) -> [Effect]? {
        guard let reading = replyState.ahead.reading, reading.id == id else { return nil }
        replyState.ahead.askFirst = replyState.ahead.picked != nil || aheadPointed
        (replyState.ahead.reading, replyState.ahead.timedOut, replyState.ahead.picked) = (nil, true, nil)
        return forField([.notice(message), .showPanel])
    }

    /// The hint where nothing is readable and the text points (or the row was picked), once a draft: a screenshot pasted
    /// is the way then.
    private func aheadHint(picked: Bool = false) -> [Effect] {
        guard replyState.ahead.unreadable, !replyState.ahead.hinted, picked || aheadPointed else { return [] }
        replyState.ahead.hinted = true
        return [.notice(FrontContext.nothingReadable(InterfaceWords(language: messages.language)))]
    }

    // MARK: Picking

    /// The draft as a pick finds it (`HeldDraft`): its text, the pinyin composed, and the row highlighted.
    private var aheadDraft: HeldDraft {
        let rows = oneAt == nil ? questionAskRows : oneAtRows
        let index = oneAt == nil ? questionAskHighlighted : oneAtHighlighted
        let row = index.flatMap { rows.indices.contains($0) ? rows[$0].id : nil }
        return HeldDraft(draft: draft, composing: engineState.isComposing ? engineState.preedit : "", oneAt: oneAt?.text, row: row)
    }

    /// The row with what's in front picked: with a read that stands for the window (`aheadFresh`), the request goes with
    /// it; else it waits for a read (the one under way, or one asked for now) and nothing is sent yet.
    func pickAhead() -> [Effect] {
        guard offersAhead else { return [] }
        if aheadFresh { return sendAhead() }
        replyState.ahead.picked = aheadDraft
        replyState.ahead.pause = nil
        return replyState.ahead.reading == nil ? [askAhead(), .showPanel] : [.showPanel]
    }

    /// The request with the window as last read: one @'s Ask AI with it attached (`Attachment.front`, which the request
    /// takes as a screenshot's text: `withAttached`), `@question`'s started.
    private func sendAhead() -> [Effect] {
        guard let context = replyState.ahead.read?.context else { return [] }
        replyState.ahead.picked = nil
        attachment = .front(.ready(context))
        guard oneAt == nil else { return writeOneAt(.question) }
        setLevelOnePhase()
        return startAction().effects
    }

    /// The action key, ⏎ or Tab on one @ (`run`: not Tab): a pointer that ends the text counts now, as after a pause, then
    /// the highlighted row is done.
    func doHighlightedOneAtFinal(run: Bool) -> [Effect] {
        if asksAhead { replyState.ahead.paused = askText }
        return doHighlightedOneAt(run: run)
    }

    /// The action key on `@question` (`startAction`): the row with what's in front highlighted, it is taken (a read that
    /// stands for the window: attached, `withAttached` takes it) or waited for (nothing sent yet: `waitForAhead`). A
    /// pointer that ends the text counts now.
    func attachAheadIfChosen() {
        guard draftCommand == .question, asksAhead else { return }
        replyState.ahead.paused = askText
        guard let index = questionAskHighlighted, questionAskRows[index] == .askFront, aheadFresh,
              let context = replyState.ahead.read?.context else { return }
        replyState.ahead.picked = nil
        attachment = .front(.ready(context))
    }

    /// `@question` with the row with what's in front chosen and no read that stands for the window: nothing is sent, the
    /// read waited for (`pickAhead`). Nil: nothing to wait for.
    func waitForAhead() -> [Effect]? {
        guard draftCommand == .question, offersAhead, let index = questionAskHighlighted,
              questionAskRows[index] == .askFront else { return nil }
        return pickAhead()
    }

    // MARK: `@question`'s rows

    /// `@question`'s own rows while its text may take the window (`offersAhead`) and isn't composed as pinyin: Ask AI's two
    /// (`askRows`), before the recent questions (`questionMatches`). None otherwise: the panel as before.
    public var questionAskRows: [OneAt.Action] {
        guard draftCommand == .question, !engineState.isComposing, offersAhead else { return [] }
        return OneAt.askRows(pointed: aheadPointed)
    }

    /// The row of `questionAskRows` highlighted: the one moved to with ↑↓ on this draft, else the first; nil while a
    /// recent question is (`questionHighlight`) or there are none.
    public var questionAskHighlighted: Int? {
        let rows = questionAskRows
        guard !rows.isEmpty, questionHighlight == nil else { return nil }
        guard let choice = replyState.ahead.choice, choice.draft == draft else { return 0 }
        return rows.firstIndex { $0.id == choice.id } ?? 0
    }

    /// ↑↓ over `@question`'s rows, Ask AI's then the recent questions', round the ends. Nil: none of its own.
    func moveQuestionRows(up: Bool) -> [Effect]? {
        let rows = questionAskRows, found = questionMatches
        guard !rows.isEmpty else { return nil }
        let count = rows.count + found.count
        let current = questionHighlight.map { rows.count + $0 } ?? questionAskHighlighted ?? 0
        let next = ((current + (up ? -1 : 1)) % count + count) % count
        if next < rows.count {
            (replyState.ahead.choice, questionPick) = ((rows[next].id, draft), nil)
        } else {
            (replyState.ahead.choice, questionPick) = (nil, (next - rows.count, draft))
        }
        return [.showPanel]
    }

    /// `@question`'s row `index` clicked or picked by its number (`questionAskRows`, then the recent questions): done as
    /// the action key does it.
    func chooseQuestionRow(_ index: Int) -> [Effect] {
        let rows = questionAskRows
        guard index >= rows.count else {
            (replyState.ahead.choice, questionPick) = ((rows[index].id, draft), nil)
            return actionKeyPressed() ?? []
        }
        return showSavedAnswer(at: index - rows.count)
    }
}
