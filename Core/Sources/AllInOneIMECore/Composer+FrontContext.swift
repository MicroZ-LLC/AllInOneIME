import Foundation

// MARK: - The window in front, read for a request that points at it

/// "@ 这个怎么回", "@ 总结这个", "@translate this": a request that points at what is in front of the user (`FrontPointer`)
/// takes the text of the window the field is in (`FrontContext`), read by the shell on request, without copy and paste.
/// It is one more attachment (`Attachment.front`), the third source after the selection and what is pasted (⌃V): the first
/// that exists wins, never two. It is asked for once a draft, as soon as the text typed points at the window, while the user
/// types on (`Effect.readFrontContext`, answered by `frontContextRead`); the panel names it before anything is sent
/// (`SessionText.attachmentHeader`), and the action key waits for it as for a screenshot being read. Only for the AI's
/// commands (`takesFrontContext`) and one @; never with a selection, an attachment, secure input, No AI or the switch off
/// (`readsFrontContext`, `Config.agentPageContext`). ⌫ with nothing typed after the command (or the magic key) takes it
/// away, and it doesn't come back in that draft. As a screenshot's text: the request only the pointer ("@translate 这个"),
/// it is the text worked on; with more, context (`Prompt.withFrontContext`). `@improve` and `@translate` take no context:
/// with more than the pointer typed they work on what is typed, as without it, and the window is set aside meanwhile
/// (`frontInUse`): the panel shows it only while it would go.
extension Composer {
    /// The window's text being read, or read.
    public enum Front: Equatable, Sendable {
        case reading
        case ready(FrontContext)
    }

    /// Whether the window in front may be read for a request that points at it (set by the session: `Config.agentPageContext`,
    /// and not where the field's text stays here, `FieldInfo.textStaysHere`); a composer on its own reads none.
    public var readsFrontContext: () -> Bool {
        get { replyState.readsFront }
        set { replyState.readsFront = newValue }
    }

    /// Whether the action key waits for the window being read (on the draft, not set aside).
    public var readingFrontContext: Bool { attachment == .front(.reading) }

    /// Whether `command` takes the window's text: the AI's commands typed through @ (`@question`, `@reply`, `@translate`,
    /// `@improve`, a prompt command, a prompt plugin); not `@agent` (it takes the page itself), `@note`, `@reminder`, a
    /// program, a script.
    public static func takesFrontContext(_ command: Command) -> Bool {
        (command.kind == .generate || command.kind == .convert) && command.script == nil && command != .agent
    }

    /// The window read for request `id` (`Effect.readFrontContext`): the attachment is ready, the panel names it. Nil (or
    /// nothing in it): nothing readable here, no attachment, a notice once (a screenshot pasted is the way then). If the
    /// action key was pressed meanwhile, the command runs now, with it or without it. Another read's answer does nothing.
    public func frontContextRead(_ context: FrontContext?, id: Int) -> [Effect] {
        guard replyState.frontID == id, front == .reading else { return [] }
        replyState.frontID = nil
        let start = replyState.startWhenRead
        replyState.startWhenRead = false
        var effects: [Effect] = [.updateMarkedText, .showPanel]
        if let context, !context.isEmpty {
            front = .ready(context)
        } else {
            front = nil
            effects.insert(.notice(FrontContext.nothingReadable(InterfaceWords(language: messages.language))), at: 0)
        }
        if start, !isLevelTwo, draftCommand != nil {
            setLevelOnePhase()
            effects += startAction().effects
        }
        return forField(effects)
    }

    /// The read of request `id` failed (`message` says why: it took longer than `FrontContext.timeout`): the attachment
    /// goes, and a request waiting for it isn't sent, as for a screenshot that couldn't be read.
    public func frontContextFailed(_ message: String, id: Int) -> [Effect] {
        guard replyState.frontID == id, front == .reading else { return [] }
        replyState.frontID = nil
        replyState.startWhenRead = false
        front = nil
        return forField([.notice(message), .updateMarkedText, wantsPanel ? .showPanel : .hidePanel])
    }

    /// What `forField` adds to `effects`: the window asked for, once, when the draft points at it now (`frontWanted`);
    /// before that, the window read put on the draft, or set aside, as the draft now takes it (`frontInUse`).
    func askFrontIfPointed(after effects: [Effect]) -> [Effect] {
        followFrontUse()
        guard frontWanted else { return [] }
        return [askFront()] + (effects.contains(.showPanel) ? [] : [.showPanel])
    }

    /// The action key on a draft that points at the window: asked for now if it wasn't (the key converted the pinyin that
    /// points), and the command waits while it is read, as for a screenshot (`startWhenRead`). Nil: nothing to wait for
    /// (a command that doesn't take it doesn't wait for it).
    func waitForFront() -> Response? {
        followFrontUse()
        if frontWanted {
            let ask = askFront()
            replyState.startWhenRead = true
            return .consumed([ask, .updateMarkedText, .showPanel])
        }
        guard readingFrontContext else { return nil }
        replyState.startWhenRead = true
        return .consumed([.notice(FrontContext.reading(InterfaceWords(language: messages.language))), .showPanel])
    }

    /// Whether the window is to be asked for now: the switch on, AI here and no secure input, an AI command's draft (or one
    /// @) whose text points at it (`FrontPointer`) and would take it (`frontInUse`), with no selection (nor one being read)
    /// and nothing attached, and not asked for (or taken away) in this draft yet.
    var frontWanted: Bool {
        // The draft's own state first: this runs on every key (`forField`), the session's hooks only for a draft.
        guard !draft.isEmpty, !replyState.frontDone, attachment == nil, selection == nil, !selectionPending, !isLevelTwo,
              voice == .off, frontInUse, readsFrontContext(), aiAllowed(), !secureInputActive() else { return false }
        return FrontPointer.points(at: draftCommand == nil ? String(draft.dropFirst(commandTrigger.count)) : sentText)
    }

    /// Whether the draft takes the window now: one @ (the row picked decides), or a command that takes it
    /// (`takesFrontContext`); `@improve` and `@translate`, which take no context, only with nothing typed but the pointer.
    var frontInUse: Bool {
        guard let command = draftCommand else { return oneAt != nil }
        guard Self.takesFrontContext(command) else { return false }
        return command.kind != .convert || sentText.isEmpty || FrontPointer.isOnlyPointer(sentText)
    }

    /// The window being read or read, attached or set aside (nil: none). Set: attached when the draft takes it
    /// (`frontInUse`), else set aside.
    var front: Front? {
        get {
            if case let .front(front)? = attachment { return front }
            return replyState.frontAside
        }
        set {
            replyState.frontAside = nil
            if case .front? = attachment { attachment = nil }
            guard let newValue else { return }
            if frontInUse { attachment = .front(newValue) } else { replyState.frontAside = newValue }
        }
    }

    /// The window on the draft while it takes it, set aside while it doesn't, back once it does again.
    private func followFrontUse() {
        if case let .front(attached)? = attachment, !frontInUse {
            front = attached
        } else if attachment == nil, let aside = replyState.frontAside, frontInUse {
            front = aside
        }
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

    /// What is typed after the command, as the request takes it with the window attached: nothing when it is only the
    /// pointer (`FrontPointer.isOnlyPointer`: the window's text is then the text worked on).
    func typedBesideFront(_ typed: String) -> String {
        guard case .front(.ready)? = attachment, FrontPointer.isOnlyPointer(typed) else { return typed }
        return ""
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
}
