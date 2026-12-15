import Foundation

// A save to notes or Reminders told where the user is (moved out of InputSession.swift, which may not grow).
extension InputSession {
    /// How a save went, told where the user is: in this field while it's the one the save came from, else in the one being
    /// typed in now, else near the pointer (`SessionOutput.noticeElsewhere`). A failed save loses nothing: its text is back
    /// in the draft when nothing else is being typed here, else on the clipboard; on the clipboard as well when the user has
    /// to fix something first (going to the settings takes the focus, which commits the draft).
    func saved(_ outcome: SaveOutcome) {
        guard outcome.fieldSession == fieldSession else {
            let (notice, long, copy) = outcome.elsewhere
            if let copy { emit(.copy(copy)) }
            emit(.noticeElsewhere(notice, long: long, endingHere: outcome.progress))
            return
        }
        switch outcome.result {
        case let .saved(notice):
            say(notice)
        case let .failed(reason, command, text, needsTheUser):
            if let effects = composer.restoreDraft(command, text: text) {
                perform(effects)
                if needsTheUser { emit(.copy(text)) }
                say(needsTheUser ? tr("原文也复制到了剪贴板。", "The text is on the clipboard too. ") + reason : reason, long: needsTheUser)
            } else {
                let (notice, long, copy) = outcome.elsewhere
                if let copy { emit(.copy(copy)) }
                say(notice, long: long)
            }
        }
    }
}
