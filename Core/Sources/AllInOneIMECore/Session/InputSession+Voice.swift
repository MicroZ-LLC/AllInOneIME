import Foundation

extension InputSession {
    /// Dictation `id` starts (`Composer.startVoice`): the shell records. The token suggestions' rows were for ends (what is
    /// heard goes in as no typing does): their rows go, and don't come back for it once the words are in. Hands-free, its
    /// silence's clock starts (`voiceSilenceElapsed`), and its limit in all, as the settings say it now (one timer, which
    /// a change of the setting meanwhile doesn't move: `voiceLimitReached`).
    func voiceStarts(id: Int, language: Language) {
        suggestionsBoundary()
        suggestionsUpdate()
        emit(.platform(.startVoice(id: id, language: language)))
        guard composer.listensHandsFree, composer.voice.id == id else { return }
        voiceHeardAt = services.uptime()
        emit(.startTimer(.voiceSilence(id), after: Composer.voiceSilenceLimit))
        emit(.startTimer(.voiceLimit(id), after: services.loadSettings().voiceLimit))
    }

    /// Dictation as the shell recorded it (`SessionEvent.voice`), to the composer. New words heard hands-free start its
    /// silence's clock again: the recognizer tells what it heard so far as each word comes, so words that differ from those
    /// told before are speech (the same told again, the recognizer settling them, are none). The microphone's loudness
    /// isn't asked: no one threshold fits every microphone and room (a fan's hum may stay above it), and speech with no
    /// word recognized would put nothing in anyway.
    func voiceHeard(_ update: VoiceUpdate) {
        switch update {
        case let .text(text, id):
            if composer.listensHandsFree, composer.voice.id == id, text != composer.voice.text { voiceHeardAt = services.uptime() }
            perform(composer.voiceText(text, id: id))
        case let .finished(text, id): perform(composer.voiceFinished(text, id: id))
        case let .failed(message, id): perform(composer.voiceFailed(message, id: id))
        }
    }

    /// `TimerID.voiceSilence`: hands-free dictation `id` that heard no new words for `Composer.voiceSilenceLimit` stops by
    /// itself (`Composer.voiceSilent`); one that heard some meanwhile waits out the rest (one timer a recording, not one
    /// for each word). Nothing once it ended, also if another records now.
    func voiceSilenceElapsed(_ id: Int) {
        guard composer.listensHandsFree, composer.voice.id == id else { return }
        let rest = voiceHeardAt + Composer.voiceSilenceLimit - services.uptime()
        if rest > 0 { emit(.startTimer(.voiceSilence(id), after: rest)) } else { perform(composer.voiceSilent(id: id)) }
    }

    /// `TimerID.voiceLimit`: hands-free dictation `id` has gone on for its limit in all, words heard all along or not, and
    /// stops by itself (`Composer.voiceLimitReached`). Nothing once it ended, also if another records now: the timer is
    /// the recording's own (the ids are new for each).
    func voiceLimitReached(_ id: Int) {
        guard composer.listensHandsFree, composer.voice.id == id else { return }
        perform(composer.voiceLimitReached(id: id))
    }

    /// The user went away from the device without leaving the field (the Mac: the screen locked, the displays or the Mac
    /// asleep, another user's session switched to): a recording, held or hands-free, stops as when the focus leaves
    /// (`Composer.leftWhileListening`): the microphone released, nothing heard goes in, now or later. One stopped and
    /// being recognized goes in as it would; what else is being typed stays for the user's return, but the window in front
    /// waited for (a typing pause, a read, a key held for it) is dropped: nothing is read or sent while away (R10.8).
    public func userAway() -> [SessionOutput] {
        collect {
            composer.dropAheadPending()
            guard composer.voice.isListening else { return }
            log.notice("away from the device: the recording stops, nothing of it goes in")
            perform(composer.leftWhileListening(.away))
        }
    }
}
