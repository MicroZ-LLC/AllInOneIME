import Foundation

// MARK: - A screenshot asked about (⌃V into a question or a follow-up)

/// ⌃V (⌘V where a draft takes pastes) with an image on the clipboard while asking AI: an `@question` draft, one @'s text
/// (Ask AI goes first then), or a follow-up being typed in the conversation. Its text is read on the device as for any
/// command (Composer+Reply.swift); the image, made smaller (`PromptImage`), goes with the question to an AI that can see
/// it (`aiSeesImages`), the text with it either way (`QuestionConversation.attachments`). A screenshot with no text is
/// kept only for such an AI. A question asked with one isn't kept in the recent questions (`rememberAnswer`).
extension Composer {
    /// Whether the AI the questions go to can see an image (set by the session from the AI chosen:
    /// `Provider.seesImages`, or a question session's CLI, which all can).
    public var aiSeesImages: () -> Bool {
        get { replyState.seesImages }
        set { replyState.seesImages = newValue }
    }

    /// A screenshot pasted while a follow-up is typed: being read, then ready; sent with the follow-up (`runRefine`).
    public var followUpAttachment: Attachment? { replyState.followUp }

    /// The draft asks AI a question: `@question`, or one @'s text (Ask AI is offered first with a screenshot).
    var asksWithScreenshot: Bool { draftCommand == .question || (draftCommand == nil && oneAt != nil && aiAllowed()) }

    /// The image of the screenshot attached goes to the AI with it (the panel's header says so): one was made, and the AI
    /// can see it.
    var sendsScreenshotImage: Bool { asksWithScreenshot && replyState.image != nil && aiSeesImages() }

    /// A follow-up's screenshot is ready: it can be asked about with nothing typed, as a first question can.
    var followUpScreenshotReady: Bool {
        guard isQuestionChat, case .screenshot(.ready)? = replyState.followUp else { return false }
        return true
    }

    /// The follow-up's screenshot goes with its image (`sendsScreenshotImage`'s, for the line).
    var sendsFollowUpImage: Bool { replyState.followUpImage != nil && aiSeesImages() }

    /// A screenshot went with the question or a follow-up: the conversation isn't kept (`rememberAnswer`).
    var hasQuestionScreenshot: Bool { !(questionConversation?.attachments.isEmpty ?? true) }

    /// The first question's attachment (`QuestionConversation.attachments[0]`): the screenshot's text and its image.
    func questionAttachments(_ command: Command) -> [Int: QuestionConversation.Attachment] {
        guard command == .question, let text = screenshotText(for: command) else { return [:] }
        return [0: QuestionConversation.Attachment(text: text, image: replyState.image)]
    }

    /// `conversation` with the follow-up's screenshot, ready, as the round just added (`runRefine`); it goes from the line.
    /// Its text isn't the user's (it could tell the agent to send the conversation somewhere): from now on the session's
    /// web tools reach only the addresses typed (`SessionWeb`), as for a first question with a screenshot; the follow-up's
    /// own are added after (`runRefine`). A round taken back doesn't open them again.
    func withFollowUpAttachment(_ conversation: QuestionConversation) -> QuestionConversation {
        guard case let .screenshot(.ready(text))? = replyState.followUp else { return conversation }
        var conversation = conversation
        if case .open = conversation.web { conversation.web = .only([]) }
        conversation.attachments[refinements.count] = QuestionConversation.Attachment(text: text.text, image: replyState.followUpImage)
        let sent = (text, replyState.followUpImage)
        replyState.followUpEnded()
        replyState.sentFollowUp = sent
        return conversation
    }

    /// The last round taken back (⌫ a round back, or its follow-up failed: `failed`), its screenshot with it: never sent
    /// with another follow-up. A failed one's screenshot goes back on the line, shown, with its question (unless another
    /// was pasted meanwhile), to be sent again or taken away with ⌫.
    func popRound(failed: Bool = false) -> Refinement.Turn? {
        guard let turn = refinements.popLast() else { return nil }
        let removed = questionConversation?.attachments.removeValue(forKey: refinements.count + 1)
        if failed, removed != nil, replyState.followUp == nil, let sent = replyState.sentFollowUp {
            (replyState.followUp, replyState.followUpImage) = (.screenshot(.ready(sent.text)), sent.image)
        }
        replyState.sentFollowUp = nil
        return turn
    }

    /// ⌃V (`ModifierRoles.pasteAnywhere`; where there is none, ⌘V outside the apps that paste on it themselves:
    /// `pastesIntoDraft`) while a follow-up can be typed: the clipboard is read for it (`followUpPasted`). ⌘V too in a
    /// conversation (0.7.8: its line is a text field, in every app; `handleChatLineKey` takes it before the app can); on
    /// another AI's results it stays the app's, as other shortcuts at level two. Nil: another key.
    func followUpPasteKey(_ event: KeyEvent) -> Response? {
        guard typesRefine, !showsHandoff, event.charactersIgnoringModifiers.lowercased() == "v" else { return nil }
        let modifiers = event.modifiers.subtracting(.capsLock), roles = modifierRoles, primary = Modifiers.kind(roles.primary)
        let paste = roles.pasteAnywhere.map { modifiers == Modifiers.kind($0) } ?? false
            || modifiers == primary && (pastesIntoDraft || isQuestionChat)
        guard paste else { return nil }
        var effects: [Effect] = []
        if let engine, engine.snapshot().isComposing { effects += convertComposition(engine) }
        return .consumed(effects + [.showPanel, requestClipboard()])
    }

    /// The clipboard read for a follow-up: its text goes on the line (one line) at the caret, in place of the selection (a
    /// step of its own to undo: `LineEditor`), each of its addresses marked with its site (`siteMarks`), never reached as
    /// typed once what of it is still on the line is sent (`followUpWeb`); an image is a screenshot for it.
    func followUpPasted(_ content: ClipboardContent) -> [Effect] {
        guard isQuestionChat, typesRefine else { return [] }
        switch content {
        case let .text(text):
            if text.utf16.count > Self.maxPasteLength * 8 { return [.notice(messages.pasteTooLong)] }
            let line = Self.oneLine(text)
            guard !line.isEmpty else { return [.notice(messages.nothingToPaste)] }
            let kept = refineText.count - (refineEditor.selection?.count ?? 0)
            guard kept + line.count <= Self.maxPasteLength else { return [.notice(messages.pasteTooLong)] }
            refineEditor.insert(line, as: .other, marking: Self.siteMarks(in: line))
            replyState.linePasted = true
            (highlightOverride, chatTextSelection) = (nil, nil)  // on the next question's line, as typing it (`chatHighlight`)
            return [.showPanel]
        case let .image(image):
            guard image.count <= Self.maxImageBytes else { return [.notice(messages.reply.imageTooLarge), .showPanel] }
            replyState.counter += 1
            replyState.followUpRecognition = replyState.counter
            replyState.followUp = .screenshot(.recognizing)
            replyState.followUpImage = nil
            return [.showPanel, .recognizeText(image: image, id: replyState.counter)]
        case .none:
            return [.notice(messages.nothingToPaste), .showPanel]
        }
    }

    /// What the session's web tools may reach once `instruction`, the next question's line, is sent (`runRefine`): `web`
    /// and the addresses typed in it; not one on a site pasted on a line sent (`ReplyState.pastedSites`, which the sites
    /// of what was pasted on this one, still on it as sent, join: `pasted`, the line's marks), nor any on a line with
    /// text pasted on it (`ReplyState.linePasted`), nor one in a saved question asked again (`fresh`, `reaskSaved`),
    /// which the user may not have typed (`loadThread`); either, back on the line when it fails, is as pasted
    /// (`refineFailed`).
    func followUpWeb(_ instruction: String, pasted: [LineEditor.Mark], web: SessionWeb, fresh: Bool) -> SessionWeb {
        let untyped = fresh || replyState.linePasted
        replyState.pastedSites.formUnion(pasted.map(\.tag))
        (replyState.linePasted, replyState.sentLinePasted) = (false, untyped)
        return untyped ? web : web.allowing(instruction, except: replyState.pastedSites)
    }

    /// The addresses in `line` (`SessionWeb.spans`), each marked with its site (lowercased host): the marks stay on what
    /// of them is left through the line's edits, whatever is typed or pasted next to them (review of #308: an address
    /// pasted right after a typed one reads as part of it).
    private static func siteMarks(in line: String) -> [LineEditor.Mark] {
        SessionWeb.spans(in: line).compactMap { url, range in
            guard let site = url.host?.lowercased() else { return nil }
            let start = line.distance(from: line.startIndex, to: range.lowerBound)
            return LineEditor.Mark(start..<(start + line.distance(from: range.lowerBound, to: range.upperBound)), tag: site)
        }
    }

    /// The follow-up's screenshot read: ready (with no text, only for an AI that can see the image), or gone with a notice.
    func followUpScreenshotRead(_ text: ScreenText?, image: PromptImage?) -> [Effect] {
        replyState.followUpRecognition = nil
        guard case .screenshot(.recognizing)? = replyState.followUp else { return [] }
        let imageAlone = image != nil && aiSeesImages()
        guard let text = text ?? (imageAlone ? ScreenText(lines: []) : nil), !text.text.isEmpty || imageAlone else {
            replyState.followUpEnded()
            return [.notice(messages.reply.noText), .showPanel]
        }
        replyState.followUp = .screenshot(.ready(text))
        replyState.followUpImage = image
        return [.showPanel]
    }

    /// The follow-up's screenshot couldn't be read (`message` says why): it goes.
    func followUpRecognitionFailed(_ message: String) -> [Effect] {
        guard replyState.followUp != nil else { return [] }
        replyState.followUpEnded()
        return [.notice(message), .showPanel]
    }

    /// ⏎ on a follow-up while its screenshot is read: it waits (the reading is quick). ⌫ on an empty line with one
    /// attached: it goes, before ⌫ steps back a round. Nil: neither.
    func followUpAttachmentKey(_ event: KeyEvent) -> Response? {
        guard replyState.followUp != nil, event.modifiers.subtracting(.capsLock).isEmpty else { return nil }
        if event.key == .enter || event.key == .keypadEnter, case .screenshot(.recognizing)? = replyState.followUp {
            return .consumed([.notice(messages.reply.reading), .showPanel])
        }
        if event.key == .backspace, refineText.isEmpty, !(engine?.snapshot().isComposing ?? false) {
            replyState.followUpEnded()
            return .consumed([.showPanel])
        }
        return nil
    }

    /// A command picked from one @'s list with a screenshot attached: one without AI (`pastesScreenshot`) gets its text
    /// pasted into the draft, as it would have been pasted into its own; an AI command keeps it attached.
    func pasteAttachedScreenshot(for command: Command) -> [Effect] {
        guard !isLevelTwo, case let .screenshot(.ready(text))? = attachment, Self.pastesScreenshot(command), !text.text.isEmpty
        else { return [] }
        (attachment, replyState.image) = (nil, nil)
        return insertPasted(text.text)
    }

    /// One @'s rows with a screenshot attached (or the window's read too slow: `attachmentPutsAskFirst`): Ask AI first (it
    /// is what a screenshot is pasted for).
    func screenshotFirst(_ rows: [OneAt.Action]) -> [OneAt.Action] {
        guard attachmentPutsAskFirst, let ask = rows.firstIndex(where: { if case .write(.question) = $0 { true } else { false } })
        else { return rows }
        var rows = rows
        rows.insert(rows.remove(at: ask), at: 0)
        return rows
    }
}
