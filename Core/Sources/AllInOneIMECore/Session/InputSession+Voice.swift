import Foundation

extension InputSession {
    /// Dictation `id` starts (`Composer.startVoice`): the shell records. The token suggestions' rows were for ends (what is
    /// heard goes in as no typing does): their rows go, and don't come back for it once the words are in.
    func voiceStarts(id: Int, language: Language) {
        suggestionsBoundary()
        suggestionsUpdate()
        emit(.platform(.startVoice(id: id, language: language)))
    }

    /// The user went away from the device without leaving the field (the Mac: the screen locked, the displays or the Mac
    /// asleep, another user's session switched to): a recording, held or hands-free, stops as when the focus leaves
    /// (`Composer.leftWhileListening`): the microphone released, nothing heard goes in, now or later. One stopped and
    /// being recognized goes in as it would; what else is being typed stays for the user's return.
    public func userAway() -> [SessionOutput] {
        collect {
            guard composer.voice.isListening else { return }
            log.notice("away from the device: the recording stops, nothing of it goes in")
            perform(composer.leftWhileListening())
        }
    }
}
