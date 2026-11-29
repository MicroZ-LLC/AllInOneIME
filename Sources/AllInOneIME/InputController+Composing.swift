import AllInOneIMECore
import AllInOneIMEMac
import InputMethodKit

extension AllInOneIMEInputController {
    /// Whether what a key that composes puts in goes in as marked text during it (`marksRow`, a page's app). For a command
    /// written on the selection (`Composer.draftInPanel`) nothing may be marked at the caret (it would take the
    /// selection's place): only the selected text itself, in its own place (`selectionKeyMark`), where the text input
    /// protocol told it; nothing while it is still being read after the key (`selectionPending`), nor for one it didn't.
    @MainActor
    func composingKeyMarks(in target: IMKTextInput?) -> Bool {
        guard composer.draftInPanel else { return marksRow(in: target) }
        return selectionKeyMark != nil && marksRow(in: target)
    }

    /// The selection a command is written on, as a key that composes marks it (`markKeyAddingNothing`): its text and its
    /// range in the field. Nil while it is read after the key (`selectionPending`), where the field told no range, or where
    /// the text read isn't all of the range (committed, it would take the rest out).
    @MainActor
    var selectionKeyMark: (text: String, range: NSRange)? {
        guard !composer.selectionPending, let selection = composer.selection, let range = selection.range,
              (selection.text as NSString).length == range.count else { return nil }
        return (selection.text, NSRange(location: range.lowerBound, length: range.count))
    }

    /// A key the input method took that put nothing in, in an app built on Chromium or Electron (`marksRow`): kept from
    /// the page. A key that composes (`composes`): a space marked at the caret and taken out once the key is done, the
    /// field's own text never marked again (a page that emptied the field still tells the text it had: #115, the real
    /// Brave put it back). A row that adds nothing: what is before the caret, marked in its place (`markBeforeCaret`).
    /// The key that starts a command on the selection (the command trigger), or one written on it (`selectionKeyMark`):
    /// the selected text marked in its own place and committed as it was, so nothing is lost and the page doesn't act on
    /// the key (WeChat typed "~" over the selection); the field's selection is a caret after it then, which the session
    /// counts as unchanged (`SessionText.selectionUnchanged`).
    @MainActor
    func markKeyAddingNothing(in target: IMKTextInput, composes: Bool) {
        if composes, composer.draftInPanel, let mark = selectionKeyMark {
            markRow(mark.text, replacing: mark.range, in: target, for: "a key that composes, on the selection a command is written on")
        } else if composes {
            markRow(" ", replacing: nil, in: target, for: "a key that composes", takenOut: true)
        } else {
            markBeforeCaret(in: target, for: "a row put in by a key, adding nothing")
        }
    }

    /// Whether what a key the rows took puts in (`SessionOutput.rowByKey`: a row), or nothing (`rowsTookKey`: ↓ ↑ → Esc),
    /// goes in as marked text during the key in `client` (`markRow`): only in an app built on Chromium or Electron
    /// (`chromiumApp`), whose page would get the key as well; not in a terminal (its keys go to a shell, and it takes no
    /// marked text in place of a range), nor where marked text of ours is in the field before the key (Code's word: the
    /// page has the key as the input method's already). Everywhere else (AppKit's fields, WebKit's: Messages, Notes, Mail,
    /// Safari) what the key puts in goes in as 0.6.7.1 put it, a row in the token's place with its range: those never act
    /// on a key the input method took. The same keys and rows everywhere; only how they go in differs.
    @MainActor
    func marksRow(in client: IMKTextInput?) -> Bool {
        guard !atTap, let client, !hasMarkedText else { return false }
        let app = client.bundleIdentifier()
        guard !Self.isTerminal(app: app), chromiumApp(app) else { return false }
        KeyGuard.shared.markedInstead()
        return true
    }
}
