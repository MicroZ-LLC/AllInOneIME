import Foundation

// MARK: - Ask AI's two rows: what was typed, or with what is in front

/// Wherever a typed request offers Ask AI (one @'s text, `@question`'s), the window the field is in (`FrontContext`) is
/// read on the device once typing pauses (`Effect.frontPause`, then `Effect.readFrontContext`: once a pause, one read at a
/// time), and the list offers two rows next to each other: "Ask AI", which sends what was typed, and "Ask AI · with what's
/// in front" (`OneAt.Action.askFront`), whose comment names what would go (`FrontContext.chip`). The user chooses (0.7.8,
/// revision 10). The words choose only which row is first: in one @ Ask AI keeps its place (`OneAt.actions`) and the other
/// comes right after it; where the text points at what is in front (`FrontPointer`), the other leads the list, Ask AI
/// next. The order depends on the text alone, never on what a read answered, and a key acts on the rows and the highlight
/// as the panel last showed them (`panelShown`): nothing about the key reorders the list for it (a pointer that ends the
/// text counts after a typing pause, not at the key), and nothing that changed since (a late answer from the session)
/// puts the row with what's in front under a key that didn't see it there. A row picked sends at once. A read stands for
/// the window for `aheadFor` seconds in the same app, whatever is typed meanwhile (`aheadFresh`), then the row says
/// "Reading…" again (`aheadStale`): reading wakes an app's tree (Chromium's), so a draft reads at most once in that time.
/// The row with what's in front picked with no such read ("Reading…") holds the key and sends when the read answers,
/// never once the text was edited, the highlight moved, the draft ended or the app in front changed; a pending pause or
/// read goes when the field loses the focus or the user goes away (`dropAheadPending`).
/// Nothing read leaves the device unless that row is picked. Never with a selection or an attachment (they are the
/// context), secure input, No AI, the switch off, a field that may not be read (`readsFrontContext`), a shell with no
/// reader, or a single Latin token typed (a mention, a command's name: `isOneLatinToken`). Nothing readable (an empty
/// window, WeChat 4, a read too slow): the row stays in its place, dimmed, saying so (`aheadUnreadable`), its keys send
/// nothing, and the window isn't read again in the draft; where the text points, or a key was used on it, the panel's line
/// says to paste a screenshot (`aheadSaysUnreadable`). `@translate`, `@improve`, `@reply` and prompt commands keep the
/// pointer's rule and its chip (Composer+FrontContext.swift).
extension Composer {
    /// The window read ahead for Ask AI's rows, in a draft (`ReplyState.ahead`).
    struct FrontAhead {
        /// The typing pause waited for, and the text it is for.
        var pause: (id: Int, text: String)?
        /// The read under way: the text and the app it was asked for in.
        var reading: (id: Int, text: String, app: String?)?
        /// The last read: what the row sends (`aheadFresh`).
        var read: AheadRead?
        /// Nothing readable here, or a read too slow, in this draft: the row dimmed, never read again (`aheadUnreadable`).
        var unreadable = false
        /// The draft taken by another row (one @'s) or asked again from a saved question: no row, no read, for the rest.
        var done = false
        /// A key was used on the dimmed row (or held on it when nothing was readable): the line says how (R10.4).
        var keyOnDimmed = false
        /// The text typing paused on: a pointer that ends it counts (`FrontPointer`).
        var paused: String?
        /// `aheadPointed` worked out for a text (and whether a pointer ending it counted): the rows ask for it many times
        /// a key, and the word lists' rule takes a while.
        var pointed: (text: String, final: Bool, points: Bool)?
        /// `asksAhead` worked out for the draft as it was (`AheadGate`): the rows ask for it many times a key.
        var gate: (key: AheadGate, asks: Bool)?
        /// `@question`'s row moved to with ↑↓, and the draft it was moved on.
        var choice: (id: String, draft: String)?
        /// The row with what's in front picked before its read was in: the draft it was picked on (it is sent only on it).
        var picked: HeldDraft?
        /// `@question`'s row the action key acts on, as the panel showed it before the key (`onShownRow`).
        var keyRow: OneAt.Action?
        /// The rows as the panel last showed them (`panelShown`); nil: no panel shown for the draft by a session.
        var shown: ShownRows?
    }

    /// One @'s rows or `@question`'s own (`questionAskRows`) as a panel showed them: the first on screen, the highlighted.
    struct ShownRows: Equatable {
        var rows: [OneAt.Action] = []
        var first = 0
        var highlighted: Int?
    }

    /// A read in: its request's id (the end of its `aheadFor` is told by it: `aheadStale`), the window, the text and the
    /// app it was asked for in, and when it came in.
    struct AheadRead {
        var id: Int
        var context: FrontContext
        var text: String
        var app: String?
        var at: Date
    }

    /// What `asksAhead` depends on in the composer: the same, the same answer, until the shell says the field changed
    /// (`aheadGateChanged`).
    struct AheadGate: Equatable {
        var text: String
        var letters: String?
        var question: Bool
        var context: Bool
        var generation: Int
        var app: String?
        var on: Bool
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

    /// Whether the draft is a request that may take the window: one @'s text or `@question`'s, neither letters that start
    /// a command's name (`@tr`: a name being typed) nor a single Latin token (`isOneLatinToken`), nothing selected (nor
    /// being read) and nothing attached; the switch on (`Features.frontContext`), AI here, no secure input, a field that
    /// may be read and a shell that reads windows (`readsWindow`). Worked out once for the draft as it is (`AheadGate`):
    /// the session's answers are read again where it matters, before a read or a send (`asksAheadNow`).
    var asksAhead: Bool {
        let key = aheadGate
        if let gate = replyState.ahead.gate, gate.key == key { return gate.asks }
        return asksAheadNow
    }

    /// `asksAhead` worked out now, the session asked again.
    var asksAheadNow: Bool {
        let key = aheadGate
        let asks = key.on && key.context && aheadTextMayTakeWindow(key)
            && aiAllowed() && !secureInputActive() && readsFrontContext() && readsWindow()
        replyState.ahead.gate = (key, asks)
        return asks
    }

    private var aheadGate: AheadGate {
        let question = oneAt == nil && draftCommand == .question
        let context = !isLevelTwo && voice == .off && selection == nil && !selectionPending && attachment == nil
        return AheadGate(text: askText, letters: oneAt?.letters, question: question, context: context,
                         generation: commandsGeneration, app: appInUse(), on: Features.frontContext)
    }

    private func aheadTextMayTakeWindow(_ key: AheadGate) -> Bool {
        guard oneAt != nil || key.question, !key.text.isEmpty, !Self.isOneLatinToken(key.text) else { return false }
        return key.letters.map { matches(for: $0).isEmpty } ?? true
    }

    /// The shell's answers to `asksAhead` may have changed (the field told to be a password field or none): worked out
    /// again now; where that offers the row with what's in front or takes it away, the draft is shown again at once, its
    /// read after a pause as after an edit (R10.6 as clarified: the keys before that acted on the rows shown before; only
    /// those after it act on these).
    public func aheadGateChanged() -> [Effect] {
        let before = replyState.ahead.gate?.asks
        replyState.ahead.gate = nil
        guard !isLevelTwo, voice == .off, oneAt != nil || draftCommand == .question, asksAheadNow != before else { return [] }
        return forField([.showPanel])
    }

    /// Whether `text` is one token of Latin letters, digits and punctuation, no space (R10.7): a chat mention ("@john"),
    /// a command's name being typed, a sum, an address. Nothing is read for it and no second row offered; a space, or
    /// another script's letter (Chinese, Japanese and Korean have no spaces), makes it a request.
    static func isOneLatinToken(_ text: String) -> Bool {
        !text.contains(where: \.isWhitespace) && text.unicodeScalars.allSatisfy { !$0.properties.isAlphabetic || isLatin($0) }
    }

    private static func isLatin(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x41...0x5A, 0x61...0x7A, 0xAA, 0xBA, 0xC0...0x24F, 0x1E00...0x1EFF, 0x2C60...0x2C7F, 0xA720...0xA7FF,
             0xFF21...0xFF3A, 0xFF41...0xFF5A: return true
        default: return false
        }
    }

    /// Whether the row with what's in front is listed: the draft may take the window, and it wasn't taken by another row
    /// or asked again from a saved question. Listed dimmed where nothing is readable (`aheadUnreadable`).
    public var offersAhead: Bool { !replyState.ahead.done && asksAhead }

    /// Whether the row with what's in front is listed dimmed: nothing readable in this draft (R10.4).
    public var aheadUnreadable: Bool { replyState.ahead.unreadable && offersAhead }

    /// Whether the panel's line says the app can't be read: dimmed, and the text points or a key was used on the row.
    public var aheadSaysUnreadable: Bool { aheadUnreadable && (replyState.ahead.keyOnDimmed || aheadPointed) }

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

    /// What the row with what's in front names now: the window as last read, what goes with it. Nil ("Reading…"): being
    /// read, not read yet in this draft, or read more than `aheadFor` ago (a pick reads it again first: `aheadFresh`,
    /// `aheadStale`), or unreadable.
    public var aheadContext: FrontContext? {
        guard replyState.ahead.picked == nil, replyState.ahead.reading == nil, aheadFresh else { return nil }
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
    /// yet (a new one each time it changes; the one before ends unheard). A pick held on a draft edited since is dropped.
    /// Nothing while the draft may not take the window, Ask AI isn't listed (a command's name being typed), or nothing was
    /// readable.
    func aheadEffects() -> [Effect] {
        if let picked = replyState.ahead.picked, picked != aheadDraft { replyState.ahead.picked = nil }
        guard asksAhead, oneAt == nil || oneAtRows.contains(.askFront) else {
            replyState.ahead.pause = nil
            return []
        }
        let ahead = replyState.ahead, text = askText
        guard !ahead.unreadable, !ahead.done, ahead.read?.text != text, ahead.reading?.text != text,
              ahead.pause?.text != text, ahead.paused != text else { return [] }
        replyState.counter += 1
        replyState.ahead.pause = (replyState.counter, text)
        return [.frontPause(id: replyState.counter)]
    }

    /// The pause `id` is over (nil: not one of these): a pointer that ends the text counts now (the row with what's in
    /// front leads), and the window is read, unless a read is under way or one stands for it (`aheadFresh`).
    func aheadPaused(id: Int) -> [Effect]? {
        guard let pause = replyState.ahead.pause, pause.id == id else { return nil }
        replyState.ahead.pause = nil
        guard pause.text == askText, !replyState.ahead.done, !replyState.ahead.unreadable, asksAheadNow else { return [] }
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

    /// The read `id` answered (nil: not one of these). Read: the row names it, and a pick held for it on this very draft
    /// sends now (one asked for in another app than the one in front now is read again first). Nothing readable: the row
    /// dimmed for the draft, in its place, a pick held sends nothing (the line then says how: a screenshot, pasted).
    func aheadRead(_ context: FrontContext?, id: Int) -> [Effect]? {
        guard let reading = replyState.ahead.reading, reading.id == id else { return nil }
        let picked = replyState.ahead.picked
        (replyState.ahead.reading, replyState.ahead.picked) = (nil, nil)
        guard let context, !context.isEmpty else {
            (replyState.ahead.unreadable, replyState.ahead.read, replyState.ahead.pause) = (true, nil, nil)
            if picked != nil { replyState.ahead.keyOnDimmed = true }
            return forField([.showPanel])
        }
        replyState.ahead.read = AheadRead(id: id, context: context, text: reading.text, app: reading.app, at: now())
        guard let picked, picked == aheadDraft, !replyState.ahead.done, asksAheadNow else { return forField([.showPanel]) }
        guard aheadFresh else {
            replyState.ahead.picked = picked
            return forField([askAhead(), .showPanel])
        }
        return forField(sendAhead())
    }

    /// The read `id` is `aheadFor` old (the session tells it as a pause's end, `frontPaused`; nil: not the last read): it
    /// no longer stands, and the row says "Reading…" from now on, never naming a read a pick wouldn't send (a pick reads
    /// again first: `pickAhead`).
    func aheadStale(id: Int) -> [Effect]? {
        guard replyState.ahead.read?.id == id else { return nil }
        replyState.ahead.read?.at = .distantPast
        return offersAhead ? [.showPanel] : []
    }

    /// The read `id` took too long (nil: not one of these): nothing readable, as an empty window is (R10.4).
    func aheadFailed(id: Int) -> [Effect]? {
        aheadRead(nil, id: id)
    }

    /// The field lost the focus (its draft kept or not), or the user went away (the Mac locked or asleep): the pause
    /// waited for, the read under way and a pick held for it go (R10.8), and the session's answers are worked out again:
    /// back in the field, once it is told no password field (`aheadGateChanged`), a draft with no read in pauses again, so
    /// its "Reading…" is followed by a read.
    public func dropAheadPending() {
        (replyState.ahead.pause, replyState.ahead.reading, replyState.ahead.picked) = (nil, nil, nil)
        replyState.ahead.gate = nil
        if replyState.ahead.read == nil { replyState.ahead.paused = nil }
    }

    // MARK: Picking

    /// A panel was shown (`presented`: the composer's; else another, or none): the rows the keys and clicks act on until
    /// the next (R10.6), whatever changes meanwhile.
    func panelShown(_ presented: Bool) {
        guard presented else { return replyState.ahead.shown = ShownRows() }
        if oneAt != nil {
            let rows = oneAtRows
            let highlighted = rows.isEmpty ? nil : oneAtHighlighted
            replyState.ahead.shown = ShownRows(rows: rows, first: oneAtFirstVisible, highlighted: highlighted)
        } else {
            replyState.ahead.shown = ShownRows(rows: questionAskRows, highlighted: questionAskHighlighted)
        }
    }

    /// The row a key acts on, `row` highlighted now: the one the panel last showed highlighted wherever either is the row
    /// with what's in front (nil: it showed none), so that the window goes only with that row on screen and acted on;
    /// else `row`. With no panel shown by a session (a composer on its own), `row`.
    func keyedRow(_ row: OneAt.Action?) -> OneAt.Action? {
        guard let shown = replyState.ahead.shown else { return row }
        return Self.asShown(row, shown.highlighted.flatMap { shown.rows.indices.contains($0) ? shown.rows[$0] : nil })
    }

    /// The row a click (or its number) acts on, `row` the one at `index` among those on screen now: as `keyedRow`, the
    /// panel's row at that place.
    func clickedRow(_ row: OneAt.Action?, at index: Int) -> OneAt.Action? {
        guard let shown = replyState.ahead.shown else { return row }
        let place = shown.first + index
        return Self.asShown(row, shown.rows.indices.contains(place) ? shown.rows[place] : nil)
    }

    private static func asShown(_ row: OneAt.Action?, _ shown: OneAt.Action?) -> OneAt.Action? {
        row == .askFront || shown == .askFront ? shown : row
    }

    /// The draft as a pick finds it (`HeldDraft`): its text, the pinyin composed, the row highlighted, the app in front.
    private var aheadDraft: HeldDraft {
        let rows = oneAt == nil ? questionAskRows : oneAtRows
        let index = oneAt == nil ? questionAskHighlighted : oneAtHighlighted
        let row = index.flatMap { rows.indices.contains($0) ? rows[$0].id : nil }
        return HeldDraft(draft: draft, composing: engineState.isComposing ? engineState.preedit : "", oneAt: oneAt?.text, row: row,
                         app: appInUse())
    }

    /// The row with what's in front picked: with a read that stands for the window (`aheadFresh`), the request goes with
    /// it; else the key is held for a read (the one under way, or one asked for now) and nothing is sent yet. Dimmed
    /// (nothing readable): nothing is sent, the draft stays, and the line says how (R10.4).
    func pickAhead() -> [Effect] {
        guard !replyState.ahead.done, asksAheadNow else { return [] }
        guard !replyState.ahead.unreadable else {
            replyState.ahead.keyOnDimmed = true
            return [.showPanel]
        }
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

    /// The action key's last step on a command's draft (`actionKeyPressed`): the pinyin composed put in, as Space would
    /// pick it, then the command started; `@question` on the row of its own the panel showed highlighted, worked out
    /// before the key does anything (`keyRow`: none of the rows shows while pinyin is composed).
    func convertAndStart(_ engine: PinyinEngine) -> [Effect] {
        onShownRow {
            let effects = engine.snapshot().isComposing ? convertComposition(engine) : []
            setLevelOnePhase()
            return effects + startAction().effects
        }
    }

    /// Space as the action key on a command's draft with nothing composed (`handleDraftKey`): the command started as the
    /// other action keys start it (`convertAndStart`), `@question` on the row of its own the panel showed highlighted.
    func startOnShownRow() -> Response {
        onShownRow { startAction() }
    }

    /// The space typed by the first of the two Spaces that act in English (`handleDraftKey`): `@question`'s row moved to
    /// with ↑↓ stays highlighted over it, so the second acts on the row chosen (the draft changed: `questionAskHighlighted`).
    func insertSpaceKeepingRow() {
        let chosen = replyState.ahead.choice.flatMap { $0.draft == draft ? $0.id : nil }
        insertIntoDraft(" ")
        if let chosen { replyState.ahead.choice = (chosen, draft) }
    }

    /// `body` with `@question`'s row the panel showed highlighted as the one the action key acts on (`keyRow`), worked
    /// out before the key does anything.
    private func onShownRow<T>(_ body: () -> T) -> T {
        replyState.ahead.keyRow = keyedRow(questionAskHighlighted.map { questionAskRows[$0] })
        defer { replyState.ahead.keyRow = nil }
        return body()
    }

    /// The action key on `@question` (`startAction`): the row with what's in front as shown highlighted (`keyRow`), with a
    /// read that stands for the window, it is attached (`withAttached` takes it); else `waitForAhead` holds the key.
    func attachAheadIfChosen() {
        guard draftCommand == .question, replyState.ahead.keyRow == .askFront, !replyState.ahead.unreadable,
              asksAheadNow, aheadFresh, let context = replyState.ahead.read?.context else { return }
        replyState.ahead.picked = nil
        attachment = .front(.ready(context))
    }

    /// `@question` with the row with what's in front acted on and nothing attached for it: held for the read, or, dimmed,
    /// nothing sent (`pickAhead`). Nil: not that row.
    func waitForAhead() -> [Effect]? {
        guard draftCommand == .question, replyState.ahead.keyRow == .askFront, offersAhead else { return nil }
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

    /// ↑↓ over `@question`'s rows, Ask AI's then the recent questions', round the ends (a pick held goes). Nil: none of
    /// its own.
    func moveQuestionRows(up: Bool) -> [Effect]? {
        let rows = questionAskRows, found = questionMatches
        guard !rows.isEmpty else { return nil }
        replyState.ahead.picked = nil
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
            // The row the panel showed there, highlighted for the key that does it (`keyedRow`); none: shown again.
            guard let row = clickedRow(rows[index], at: index) else { return [.showPanel] }
            (replyState.ahead.choice, questionPick) = ((row.id, draft), nil)
            if let shown = replyState.ahead.shown { replyState.ahead.shown?.highlighted = shown.rows.firstIndex(of: row) }
            return actionKeyPressed() ?? []
        }
        return showSavedAnswer(at: index - rows.count)
    }

    /// `@question`'s dimmed row clicked (`PanelModel.Row.saysWhy`): it only says why (`pickAhead`). Nothing for another.
    func questionRowClicked(_ index: Int) -> [Effect] {
        let rows = questionAskRows
        guard rows.indices.contains(index), rows[index] == .askFront, aheadUnreadable else { return [] }
        return pickAhead()
    }
}
