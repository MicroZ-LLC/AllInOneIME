import Foundation

/// A field's input language chosen from its context (`AutoLanguage`), followed from the focus: what the shell read of the
/// conversation (`SessionOutput.readConversation`, off the key's thread), whether anything was typed or switched since,
/// and what is known of the text right before the caret (`before`: what went in since, for the English words typed in the
/// Chinese input, `EnglishWordsEngine.englishBefore`, `spaceBefore`).
struct AutoLanguageField {
    /// The focus (`InputSession.fieldSession`) the conversation was last asked about in, and what was asked.
    var asked = -1
    var parts: ConversationRead.Parts = []
    /// The conversation the field is in (`AutoLanguage.conversationKey`); nil: not known (no title read, none yet).
    var conversation: String?
    /// Whether the conversation has been read in this field.
    var read = false
    /// Text went into the field since the conversation was read or asked about (or since the last message sent):
    /// an answer coming late is no longer applied.
    var typed = false
    /// The user switched the input language in this field (Shift): nothing automatic changes it again until the
    /// conversation changes or the field is left.
    var userSwitched = false
    /// The latest timer reading the conversation again (`TimerID.autoLanguage`).
    var token = 0
    /// What is right before the caret as far as the session saw it go in; nil: not known (a click since, a key that
    /// moves the caret).
    var before: String?
    /// The input was last switched automatically, in this field or the one before (the user hasn't switched since): a
    /// field that takes the focus next starts in its app's starting input again before its own is chosen.
    var carried = false
}

extension InputSession {
    /// How long after a click or a key the app took the conversation is read again (another channel in the same field).
    static let conversationRereadDelay: TimeInterval = 1.0

    /// Whether the field's language may be chosen for it: not during secure input or in a password field, a terminal, a
    /// remote desktop, a field that starts in Code, with fewer than two inputs to choose from, or without an engine.
    var autoLanguageApplies: Bool {
        guard !secureInputActive(), passwordField != .yes, !field.terminal, !EnglishWords.isRemote(field.app),
              composer.engine != nil, !composer.coding, appliedDefaultInput != .code else { return false }
        return composer.inputLanguages.count > 1
    }

    /// A field took the focus (its starting input applied): the language last chosen automatically in another field goes
    /// back to the app's starting input (that field's, not this one's), and the conversation is asked about: its title
    /// at once where the field's text is never read (a password manager; an app that tells no field), else once the
    /// field is known to be no password field (`autoLanguagePasswordTold`).
    func autoLanguageFocused() {
        let carried = autoLanguage.carried
        autoLanguage = AutoLanguageField()
        followBefore()  // nothing known before the caret in this field yet
        guard autoLanguageApplies else { return }
        if carried, let start = appliedDefaultInput, start != composer.input, !composer.isComposing {
            composer.setInput(start)
            emit(.keyboardLayout)
        }
        // An app that tells no field (WeChat) tells no chat either: its window's title is the app's, so a language
        // remembered by it would be the whole app's. The app's starting input stands there.
        if field.tellsNoField { return }
        if field.textStaysHere {
            askConversation([.title])
        } else if passwordField == .no {
            askConversation([.title, .text, .messages])
        }
    }

    /// The shell told whether the field is a password field (`passwordFieldTold`): none, the conversation is read with
    /// the field's text; not known, only its title; one, nothing.
    func autoLanguagePasswordTold() {
        guard autoLanguage.asked != fieldSession, autoLanguageApplies, !field.textStaysHere, !field.tellsNoField else { return }
        switch passwordField {
        case .no?: askConversation([.title, .text, .messages])
        case .unknown?: askConversation([.title])
        default: break
        }
    }

    private func askConversation(_ parts: ConversationRead.Parts) {
        autoLanguage.asked = fieldSession
        autoLanguage.parts = parts
        emit(.readConversation(focus: fieldSession, parts: parts))
    }

    /// What the shell read of the conversation (`SessionEvent.conversation`), for the field that had the focus then. The
    /// first read decides the field's language; a read again (`autoLanguageTimer`) decides it again only where the
    /// conversation changed with the field empty. Nothing is applied once text went in since, while something is
    /// composed, or after the user's own switch in this conversation.
    func conversationRead(_ read: ConversationRead, focus: Int) {
        guard focus == fieldSession, autoLanguage.asked == focus, autoLanguageApplies else { return }
        let parts = autoLanguage.parts
        let key = parts.contains(.title) ? AutoLanguage.conversationKey(app: field.app, title: read.title, name: read.name) : nil
        let before = parts.contains(.text) ? read.before : nil
        if autoLanguage.read {
            // Read again: only another conversation, the field empty (as far as can be told), counts.
            guard key != nil, key != autoLanguage.conversation else { return }
            guard before.map(\.isEmpty) ?? !autoLanguage.typed else {
                autoLanguage.conversation = key
                return
            }
            autoLanguage.userSwitched = false
        } else if autoLanguage.typed {
            // The first read came after text went in: the field is the user's now. What it is in is remembered from here.
            (autoLanguage.read, autoLanguage.conversation) = (true, key)
            return
        }
        (autoLanguage.read, autoLanguage.conversation, autoLanguage.typed) = (true, key, false)
        if let before {
            setBefore(before)
            followBefore()
        }
        guard !autoLanguage.userSwitched, !composer.isComposing else { return }
        let usable = composer.inputLanguages
        let decision = AutoLanguage.decision(before: before, remembered: services.learned.conversationLanguage(key),
                                             messages: parts.contains(.messages) ? read.messages : nil, among: usable)
        // Which signal answered and lengths only, never what was read: how the trial is checked in real apps.
        let answer = decision.map { "an answer (\($0.signal.rawValue), \($0.language.rawValue);" } ?? "no answer ("
        log.notice("auto language: \(answer) title \(key == nil ? "none" : "read"), name \(read.name == nil ? "none" : "found"), \(before?.count ?? -1) characters before, \(read.messages?.count ?? -1) of messages)")
        // No answer: as before, but a language chosen automatically for another conversation goes back to the app's.
        guard let target = decision.map({ Input.language($0.language) }) ?? (autoLanguage.carried ? appliedDefaultInput : nil) else { return }
        switchAutomatically(to: target)
    }

    /// The field put in `target` as a tap of Shift puts it there (the same notice and keyboard layout), but neither a
    /// correction the app learns its starting input from (`startingCorrection`: nothing is learned in this field from
    /// now on) nor the user's switch.
    private func switchAutomatically(to target: Input) {
        guard target != composer.input, !composer.isComposing, let language = target.language else { return }
        composer.setInput(target)
        guard composer.input == target else { return }
        startingCorrection = StartingCorrection()
        autoLanguage.carried = target != appliedDefaultInput
        log.notice("auto language: the field's input switched")
        perform([.inputLanguageChanged(language), .notice(composer.messages.mode(language))])
    }

    /// A modifier changed with the field in `before` (`learningSwitched`): a switch of the input language by the user,
    /// which wins in this field from now on and is what the conversation was last typed in.
    func autoLanguageSwitched(from before: Input) {
        guard composer.input != before else { return }
        autoLanguage.userSwitched = true
        autoLanguage.carried = false
        rememberConversationLanguage()
    }

    /// `key` was answered (`handled`: the input method took it; `inserted`: what went into the field with it): what is
    /// before the caret follows it, text put in is what the conversation is typed in, and a key the app took that may
    /// change the conversation (a shortcut, an arrow, Return sending the message) has it read again after a moment.
    func autoLanguageAfterKey(_ key: KeyEvent, handled: Bool, inserted: String) {
        if !inserted.isEmpty {
            autoLanguage.typed = true
            setBefore((knownBefore ?? "") + inserted)
            rememberConversationLanguage()
        } else if !handled, key.printableText == nil {
            if key.key == .backspace, let known = knownBefore {
                setBefore(String(known.dropLast()))
            } else {
                setBefore(nil)
            }
            // Return sent the message (a chat empties its field): what is typed next is the next message's.
            if key.key == .enter || key.key == .keypadEnter { autoLanguage.typed = false }
            rereadConversation(after: Self.conversationRereadDelay)
        }
        followBefore()
    }

    /// What follows a key in the field once it is answered (`handled`, `inserted` what went in with it, `held` the word
    /// Code held before it): suggestions' rows, autocomplete's suggestion, and what is before the caret (above).
    func followKey(_ key: KeyEvent, handled: Bool, inserted: String, held: String, context: FieldContext) {
        suggestionsAfterKey(key, handled: handled, inserted: inserted, held: (held, composer.codeWord ?? ""), context: context)
        autocompleteAfterKey(key, handled: handled, inserted: inserted)
        autoLanguageAfterKey(key, handled: handled, inserted: inserted)
    }

    /// A click (`SessionEvent.pointerDown`): the caret may have moved, and the conversation may be another one now.
    func autoLanguageClicked() {
        setBefore(nil)
        followBefore()
        rereadConversation(after: Self.conversationRereadDelay)
    }

    /// The conversation read again after `delay`, where it was read with a title: only that can tell another one.
    private func rereadConversation(after delay: TimeInterval) {
        guard autoLanguage.read, autoLanguage.conversation != nil, autoLanguageApplies else { return }
        autoLanguage.token += 1
        emit(.startTimer(.autoLanguage(autoLanguage.token), after: delay))
    }

    /// `TimerID.autoLanguage`: the conversation read again, as it was the first time, with nothing composed.
    func autoLanguageTimer(_ token: Int) {
        guard token == autoLanguage.token, autoLanguage.asked == fieldSession, !composer.isComposing, autoLanguageApplies else { return }
        emit(.readConversation(focus: fieldSession, parts: autoLanguage.parts))
    }

    /// The input language in use now, kept as the one the conversation was last typed in (none in a password field, nor
    /// for Code).
    private func rememberConversationLanguage() {
        guard let key = autoLanguage.conversation, !secureInputActive(), passwordField != .yes,
              let language = composer.input.language else { return }
        services.learned.conversationTyped(key, in: language)
    }

    // MARK: What is before the caret

    /// What is before the caret as the session saw it go in; nil where it doesn't know (a click since: `pointerDown`
    /// forgets it, as a key that moves the caret does). The pointer isn't asked with each key (`caretMayHaveMoved`):
    /// where nothing else asks it, a key asks nothing of it.
    var knownBefore: String? { autoLanguage.before }

    private func setBefore(_ text: String?) {
        autoLanguage.before = text.map { String($0.suffix(AutoLanguage.scanned)) }
    }

    /// The English words among the Chinese input's candidates told what is before the caret, for the next word typed
    /// (`EnglishWordsEngine.englishBefore`, `spaceBefore`): never while one is being composed; nothing while a draft is
    /// written (a command's, Translate as You Type's): what is picked goes there, not into the field.
    func followBefore() {
        guard let englishWords else { return }
        if !composer.draft.isEmpty || composer.isLevelTwo { (englishWords.englishBefore, englishWords.spaceBefore) = (false, false) }
        guard !composer.isComposing else { return }
        let before = knownBefore
        englishWords.englishBefore = AutoLanguage.endsInEnglishWord(before)
        englishWords.spaceBefore = AutoLanguage.spaceBefore(after: before)
    }
}
