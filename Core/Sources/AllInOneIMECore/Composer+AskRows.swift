import Foundation

// MARK: - Ask AI's two rows: what was typed, or with what is in front

/// Wherever a typed request offers Ask AI (one @'s text, `@question`'s), the window the field is in (`FrontContext`) is
/// read on the device once typing pauses (`Effect.frontPause`, then `Effect.readFrontContext`: once a pause, one read at a
/// time), and the list offers two rows next to each other: "Ask AI", which sends what was typed, and "Ask AI · with what's
/// in front" (`OneAt.Action.askFront`), whose comment names what would go (`FrontContext.chip`). The user chooses; the
/// pointer words (`FrontPointer`) only choose which of the two is first (0.7.7, revision 8). A row picked sends at once.
/// The one with what's in front, picked before the read for the text as it is now is in ("Reading…"), waits for that read
/// and sends then, never one made for another text, nor once the text was edited or the highlight moved after the pick.
/// Nothing read leaves the device unless that row is picked. Never with a selection or an attachment (they are the
/// context), secure input, No AI, the switch off or a field that may not be read (`readsFrontContext`). Nothing readable
/// (an empty window, WeChat) or a read too slow: only the plain row for the rest of the draft, and, where the text points,
/// the hint to paste a screenshot. `@translate`, `@improve`, `@reply` and prompt commands keep the pointer's rule and its
/// chip (Composer+FrontContext.swift).
extension Composer {
    /// The window read ahead for Ask AI's rows, in a draft (`ReplyState.ahead`).
    struct FrontAhead {
        /// The typing pause waited for, and the text it is for.
        var pause: (id: Int, text: String)?
        /// The read under way and the text it was asked for; whether typing paused on another text meanwhile (read that
        /// one once this one is in).
        var reading: (id: Int, text: String)?
        var again = false
        /// The last read, and the text it was asked for: what the row sends while the text is that.
        var read: (context: FrontContext, text: String)?
        /// Nothing readable here, or a read too slow, in this draft, or the draft taken by another row (one @'s) or asked
        /// again from a saved question: no row, no read, for the rest of it.
        var unreadable = false
        var timedOut = false
        var done = false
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

    /// The request as it goes, the pinyin composed as its highlighted candidate: one @'s text, `@question`'s.
    var askText: String {
        if let typed = oneAt?.text { return typed.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard draftCommand == .question else { return "" }
        let state = engineState
        guard state.isComposing, state.candidates.indices.contains(state.highlighted) else { return frontRequest }
        return (frontRequest + state.candidates[state.highlighted].text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether the draft is a request that may take the window: one @'s text (not letters that start a command's name,
    /// `@tr`: a name being typed) or `@question`'s, nothing selected (nor being read) and nothing attached; AI here, no
    /// secure input, the switch on and a field that may be read.
    var asksAhead: Bool {
        guard !isLevelTwo, voice == .off, selection == nil, !selectionPending, attachment == nil else { return false }
        if let typed = oneAt {
            guard typed.letters.map({ matches(for: $0).isEmpty }) ?? true else { return false }
        } else if draftCommand != .question {
            return false
        }
        return !askText.isEmpty && aiAllowed() && !secureInputActive() && readsFrontContext()
    }

    /// Whether the row with what's in front is listed: the draft may take the window, and it wasn't found unreadable (or
    /// too slow) in this draft.
    var offersAhead: Bool {
        let ahead = replyState.ahead
        return !ahead.unreadable && !ahead.timedOut && !ahead.done && asksAhead
    }

    /// Whether the text points at what is in front (`FrontPointer`): the row with what's in front is first then. Worked
    /// out once for a text (`FrontAhead.pointed`).
    var aheadPointed: Bool {
        let text = askText, final = replyState.ahead.paused == text
        guard !text.isEmpty else { return false }
        if let known = replyState.ahead.pointed, known.text == text, known.final == final { return known.points }
        let points = FrontPointer.points(at: text, final: final)
        replyState.ahead.pointed = (text, final, points)
        return points
    }

    /// What the row with what's in front would send now: the window read for the text as it is (nil: being read, or to be).
    public var aheadContext: FrontContext? {
        guard let read = replyState.ahead.read, read.text == askText else { return nil }
        return read.context
    }

    // MARK: Reading

    /// What `forField` adds after every change: a pause waited for once the request's text is one no read is for yet (a
    /// new one each time it changes; the one before ends unheard), and the hint once the text points where nothing is
    /// readable. Nothing while the draft may not take the window, or Ask AI isn't listed (a command's name being typed).
    func aheadEffects() -> [Effect] {
        guard asksAhead, oneAt == nil || oneAtRows.contains(.write(.question)) || oneAtRows.contains(.askFront) else {
            replyState.ahead.pause = nil
            return []
        }
        let ahead = replyState.ahead, text = askText
        if ahead.unreadable || ahead.timedOut || ahead.done { return aheadHint() }
        guard ahead.read?.text != text, ahead.reading?.text != text, ahead.pause?.text != text else { return [] }
        replyState.counter += 1
        replyState.ahead.pause = (replyState.counter, text)
        return [.frontPause(id: replyState.counter)]
    }

    /// The pause `id` is over (nil: not one of these): the text typing paused on is read, unless a read is under way (then
    /// once it is in); a pointer that ends it counts now (the row with what's in front goes first).
    func aheadPaused(id: Int) -> [Effect]? {
        guard let pause = replyState.ahead.pause, pause.id == id else { return nil }
        replyState.ahead.pause = nil
        guard pause.text == askText, offersAhead else { return [] }
        replyState.ahead.paused = pause.text
        guard replyState.ahead.reading == nil else {
            replyState.ahead.again = true
            return forField([.showPanel])
        }
        return forField([askAhead(), .showPanel])
    }

    /// The read asked for, for the text as it is now.
    private func askAhead() -> Effect {
        replyState.counter += 1
        replyState.ahead.reading = (replyState.counter, askText)
        replyState.ahead.again = false
        return .readFrontContext(id: replyState.counter)
    }

    /// The read `id` answered (nil: not one of these). Read: the row names it, and a pick waiting for it on this very
    /// draft sends now. Nothing readable: the row goes for the draft, a pick waiting sends nothing, and where the text
    /// points the hint says how (a screenshot, pasted).
    func aheadRead(_ context: FrontContext?, id: Int) -> [Effect]? {
        guard let reading = replyState.ahead.reading, reading.id == id else { return nil }
        replyState.ahead.reading = nil
        guard let context, !context.isEmpty else {
            let picked = replyState.ahead.picked != nil
            (replyState.ahead.unreadable, replyState.ahead.read, replyState.ahead.picked) = (true, nil, nil)
            return forField(aheadHint(picked: picked) + [.showPanel])
        }
        replyState.ahead.read = (context, reading.text)
        if let picked = replyState.ahead.picked {
            guard picked == aheadDraft else {
                replyState.ahead.picked = nil
                return forField(readAgain() + [.showPanel])
            }
            if reading.text == askText { return forField(sendAhead()) }
            return forField([askAhead(), .showPanel])
        }
        return forField(readAgain() + [.showPanel])
    }

    /// A read asked for again once one is in: typing paused meanwhile on another text.
    private func readAgain() -> [Effect] {
        guard replyState.ahead.again, replyState.ahead.read?.text != askText, offersAhead else { return [] }
        return [askAhead()]
    }

    /// The read `id` took too long (nil: not one of these; `message` says so, and whether a pick was waiting): the row goes
    /// for the draft, a pick waiting sends nothing, and Ask AI's row sends what was typed.
    func aheadFailed(_ message: String, id: Int) -> [Effect]? {
        guard let reading = replyState.ahead.reading, reading.id == id else { return nil }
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

    /// The row with what's in front picked: read for the text as it is now, the request goes with it; else it waits for
    /// that read (asked for now, or once the one under way, for an older text, is in) and nothing is sent yet.
    func pickAhead() -> [Effect] {
        guard offersAhead else { return [] }
        if aheadContext != nil { return sendAhead() }
        replyState.ahead.picked = aheadDraft
        replyState.ahead.pause = nil
        guard let reading = replyState.ahead.reading else { return [askAhead(), .showPanel] }
        if reading.text != askText { replyState.ahead.again = true }
        return [.showPanel]
    }

    /// The request with the window read for it: one @'s Ask AI with it attached (`Attachment.front`, which the request
    /// takes as a screenshot's text: `withAttached`), `@question`'s started.
    private func sendAhead() -> [Effect] {
        guard let context = aheadContext else { return [] }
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

    /// The action key on `@question` (`startAction`): the row with what's in front highlighted, it is taken (read for the
    /// text as it is: attached, `withAttached` takes it) or waited for (nothing sent yet: `waitForAhead`). A pointer that
    /// ends the text counts now.
    func attachAheadIfChosen() {
        guard draftCommand == .question, asksAhead else { return }
        replyState.ahead.paused = askText
        guard let index = questionAskHighlighted, questionAskRows[index] == .askFront, let context = aheadContext else { return }
        replyState.ahead.picked = nil
        attachment = .front(.ready(context))
    }

    /// `@question` with the row with what's in front chosen and its read not in for this text: nothing is sent, the read
    /// waited for (`pickAhead`). Nil: nothing to wait for.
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
        return OneAt.askRows(front: true, pointed: aheadPointed)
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
