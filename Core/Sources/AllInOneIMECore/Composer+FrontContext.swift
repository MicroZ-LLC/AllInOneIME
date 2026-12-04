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

    /// Whether the action key was pressed and the request waits for the window being read: what a read that takes too long
    /// says (`FrontContext.timedOut`).
    public var startsWhenFrontRead: Bool { replyState.startWhenRead && readingFrontContext }

    /// Whether `command` takes the window's text: the AI's commands typed through @ (`@question`, `@reply`, `@translate`,
    /// `@improve`, a prompt command, a prompt plugin); not `@agent` (it takes the page itself), `@note`, `@reminder`, a
    /// program, a script.
    public static func takesFrontContext(_ command: Command) -> Bool {
        (command.kind == .generate || command.kind == .convert) && command.script == nil && command != .agent
    }

    /// The window read for request `id` (`Effect.readFrontContext`): the attachment is ready, the panel names it (set aside
    /// if the text doesn't point at it now). Nil (or nothing in it): nothing readable here, no attachment, a notice once (a
    /// screenshot pasted is the way then). If the action key was pressed meanwhile, the command runs now, with it or
    /// without it. Another read's answer does nothing.
    public func frontContextRead(_ context: FrontContext?, id: Int) -> [Effect] {
        guard replyState.frontID == id, front == .reading else { return [] }
        replyState.frontID = nil
        let start = replyState.startWhenRead
        replyState.startWhenRead = false
        var effects: [Effect] = [.updateMarkedText, .showPanel]
        if let context, !context.isEmpty {
            setFront(.ready(context), inUse: frontInUse(final: start))
        } else {
            setFront(nil, inUse: false)
            effects.insert(.notice(FrontContext.nothingReadable(InterfaceWords(language: messages.language))), at: 0)
        }
        if start, !isLevelTwo, draftCommand != nil {
            setLevelOnePhase()
            effects += startAction().effects
        }
        return forField(effects)
    }

    /// The read of request `id` failed (`message` says why: it took longer than `FrontContext.timeout`): the attachment
    /// goes, and a request waiting for it isn't sent, as for a screenshot that couldn't be read. It is read again at the
    /// action key, or once the text changes (not at once: the same read would take as long).
    public func frontContextFailed(_ message: String, id: Int) -> [Effect] {
        guard replyState.frontID == id, front == .reading else { return [] }
        replyState.frontID = nil
        replyState.startWhenRead = false
        replyState.frontDone = false
        replyState.frontRetry = frontRequest
        setFront(nil, inUse: false)
        return forField([.notice(message), .updateMarkedText, wantsPanel ? .showPanel : .hidePanel])
    }

    /// What `forField` adds to `effects`: the window on the draft or set aside as its text now has it (`followFrontUse`),
    /// then asked for, once, when the draft points at it now (`frontWanted`).
    func askFrontIfPointed(after effects: [Effect]) -> [Effect] {
        guard !draft.isEmpty, !isLevelTwo else { return [] }
        let final = replyState.startWhenRead  // the action key was pressed: the text is as it is sent
        let panel: [Effect] = effects.contains(.showPanel) || effects.contains(.hidePanel) ? [] : [.showPanel]
        let moved = followFrontUse(final: final)
        guard frontWanted(final: final) else { return moved ? panel : [] }
        return [askFront()] + panel
    }

    /// The action key on a draft that points at the window: asked for now if it wasn't (a word that ends the text counts
    /// now, or the key converted the pinyin that points), and the command waits while it is read, as for a screenshot
    /// (`startWhenRead`). Nil: nothing to wait for (a command that doesn't take it doesn't wait for it).
    func waitForFront() -> Response? {
        followFrontUse(final: true)
        if frontWanted(final: true) {
            let ask = askFront()
            replyState.startWhenRead = true
            return .consumed([ask, .updateMarkedText, .showPanel])
        }
        guard readingFrontContext else { return nil }
        replyState.startWhenRead = true
        return .consumed([.notice(FrontContext.reading(InterfaceWords(language: messages.language))), .showPanel])
    }

    /// Whether the window is to be asked for now: an AI command's draft (or one @) whose text points at it (`FrontPointer`,
    /// `final` at the action key), with no selection (nor one being read) and nothing attached, not asked for (or taken
    /// away) in this draft yet, nor read too slowly for this very text (asked again at the action key); then the switch on,
    /// a field that may be read, AI here and no secure input.
    func frontWanted(final: Bool) -> Bool {
        // The draft's own state first: this runs on every key (`forField`), the session's hooks only for a draft that points.
        guard !draft.isEmpty, !replyState.frontDone, attachment == nil, selection == nil, !selectionPending, !isLevelTwo,
              voice == .off, frontTaken else { return false }
        let text = frontRequest
        guard !text.isEmpty, final || replyState.frontRetry != text,
              FrontPointer.points(at: text, final: final, converts: draftCommand?.kind == .convert) else { return false }
        return readsFrontContext() && aiAllowed() && !secureInputActive()
    }

    /// Whether the draft takes the window at all: one @ (the row picked decides), or a command that does
    /// (`takesFrontContext`).
    var frontTaken: Bool {
        guard let command = draftCommand else { return oneAt != nil }
        return Self.takesFrontContext(command)
    }

    /// Whether the window goes with the draft now: it takes it, and its text points at it (`final`: at the action key), or
    /// nothing is typed yet.
    func frontInUse(final: Bool) -> Bool {
        guard frontTaken else { return false }
        let text = frontRequest
        return text.isEmpty || FrontPointer.points(at: text, final: final, converts: draftCommand?.kind == .convert)
    }

    /// What the request is: the text after the command, or after the magic key (one @).
    var frontRequest: String {
        let text = draftCommand == nil ? String(draft.dropFirst(commandTrigger.count)) : sentText
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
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
        replyState.frontRetry = nil
        replyState.startWhenRead = false
        attachment = .front(.reading)
        return .readFrontContext(id: replyState.counter)
    }

    /// What is typed after the command, as the request takes it at the action key (the window on the draft as the text
    /// now has it, `followFrontUse`): all of it beside the window, but nothing when it is only the pointer (the window's text
    /// is then what is asked about: `FrontPointer.isOnlyPointer`); for `@translate` and `@improve`, whose text the window's
    /// is, what is left once the pointer goes, their instruction (`FrontPointer.remainder`: "上面的，翻成日语" → "翻成日语").
    func typedBesideFront(_ typed: String) -> String {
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
    /// first row doesn't change under the user's fingers then).
    var attachmentPutsAskFirst: Bool {
        switch attachment {
        case nil, .front(.reading)?: return false
        case .screenshot?, .copiedText?, .front(.ready)?: return true
        }
    }
}
