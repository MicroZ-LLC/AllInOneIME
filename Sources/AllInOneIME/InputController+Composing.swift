import AllInOneIMECore
import AllInOneIMEMac
import InputMethodKit

extension AllInOneIMEInputController {
    /// Whether what a key that composes puts in goes in as marked text during it (`marksRow`, a page's app), one that ends
    /// a command written on the selection too (marking what `draftKeyMark` says where it puts nothing in). During one
    /// (`Composer.draftInPanel`) nothing may be marked at the caret (it would take the selection's place): nothing is,
    /// but in an app that tells no field (`FieldInfo.tellsNoField`: WeChat), where `draftKeyMark` says what is.
    @MainActor
    func composingKeyMarks(in target: IMKTextInput?) -> Bool {
        guard composer.draftInPanel else { return marksRow(in: target) }
        guard let target, FieldInfo(app: target.bundleIdentifier()).tellsNoField, draftKeyMark(in: target) != nil else {
            return false
        }
        return marksRow(in: target)
    }

    /// The selection a command is written on, as a key that composes marks it (`draftKeyMark`): its text and its range in
    /// the field. Nil while it is read after the key (`selectionPending`), where the field told no range, or where the
    /// text read isn't all of the range (committed, it would take the rest out).
    @MainActor
    var selectionKeyMark: (text: String, range: NSRange)? {
        guard !composer.selectionPending, let selection = composer.selection, let range = selection.range,
              (selection.text as NSString).length == range.count else { return nil }
        return (selection.text, NSRange(location: range.lowerBound, length: range.count))
    }

    /// What a key that composes, of a command written on the selection (`Composer.draftInPanel` before the key or after
    /// it: `draftInPanelBeforeKey`), marks during it in `target`. In an app that tells no field (`FieldInfo.tellsNoField`:
    /// WeChat, whose field types a key the input method took when nothing is marked during it: "~" in place of "hello",
    /// or "~" in an empty message box before the draft's own), the key that starts the draft on a selection read with it
    /// marks the selected text itself, in its own place (`selectionKeyMark`), while the field still has just that text
    /// selected there; committed as it was, it stays, the field's selection a caret right after it, which the session
    /// counts as unchanged (`SessionText.selectionUnchanged`). Any other key there (the trigger while the selection is
    /// read after it, `selectionPending`; one written in the panel; one that ends the draft, Esc), and the first where
    /// the field no longer selects what was read, marks a space at the caret, taken out once the key is done, never the
    /// selected text again (the field may have changed since), where the field has nothing selected (`selectsNothing`:
    /// WeChat's empty message box tells no range). Nil, nothing marked, where it has a selection the space would take
    /// the place of (marked text replaces the selection: Esc on a command on it took the selected text out), one that
    /// isn't as read or that Accessibility may still read: a key that reaches the field rather than text lost. Anywhere
    /// else no text is marked in its place (a page's would lose its formatting: Slack, Google Docs, Notion): a space at
    /// a caret, else nothing; nothing for a key that ends or goes on with the command (`draftInPanelBeforeKey`), as a
    /// Chromium or Electron app may tell a caret or `NSNotFound` with text still selected (read by Accessibility), which
    /// a marked space would take out: a key that reaches the page rather than text lost.
    @MainActor
    func draftKeyMark(in target: IMKTextInput) -> ChromiumApps.KeyMark? {
        let selected = target.selectedRange()
        guard FieldInfo(app: target.bundleIdentifier()).tellsNoField else {
            return !draftInPanelBeforeKey && selected.length == 0 ? .space : nil
        }
        if !draftInPanelBeforeKey, composer.draftInPanel, let mark = selectionKeyMark, selected == mark.range,
           target.attributedSubstring(from: mark.range)?.string == mark.text {
            return .selection(mark.range, mark.text)
        }
        return Self.selectsNothing(selected, in: target) ? .space : nil
    }

    /// Whether `selected`, the range `target` tells selected, has nothing in it a key's mark would take the place of: no
    /// range told (WeChat's empty message box: `NSNotFound`), a caret, or nothing but blanks (no selection, wherever one
    /// is read: `Composer.Selection.isNone`; a command typed over it takes its place all the same).
    @MainActor
    static func selectsNothing(_ selected: NSRange, in target: IMKTextInput) -> Bool {
        guard selected.location != NSNotFound, selected.length != NSNotFound, selected.length > 0 else { return true }
        guard selected.length <= FieldReading.maxSelection,
              let text = target.attributedSubstring(from: selected)?.string else { return false }
        return Composer.Selection.isNone(text)
    }

    /// A key the input method took that put nothing in, in an app built on Chromium or Electron (`marksRow`): kept from
    /// the page. A key that composes (`composes`): a space marked at the caret and taken out once the key is done, the
    /// field's own text never marked again (a page that emptied the field still tells the text it had: #115, the real
    /// Brave put it back); of a command written on the selection, what `draftKeyMark` says. A row that adds nothing:
    /// what is before the caret, marked in its place (`markBeforeCaret`).
    @MainActor
    func markKeyAddingNothing(in target: IMKTextInput, composes: Bool) {
        if composes, composer.draftInPanel || draftInPanelBeforeKey {
            switch draftKeyMark(in: target) {
            case let .selection(range, text)?:
                markRow(text, replacing: range, in: target, for: "the key that starts a command on the selection")
                selectionMarked = (range, text)
            case .space?:
                markRow(" ", replacing: nil, in: target, for: "a key that composes a command on the selection", takenOut: true)
            default:
                log.notice("a key that composes a command on the selection: nothing marked (the selection isn't as read, or is there)")
            }
        } else if composes {
            markRow(" ", replacing: nil, in: target, for: "a key that composes", takenOut: true)
        } else {
            markBeforeCaret(in: target, for: "a row put in by a key, adding nothing")
        }
    }

    /// How long after a result went in place of the selection its field is read back, and again: a browser tells its text
    /// late, so only what it says both times counts.
    static let replacementChecks: [TimeInterval] = [0.3, 1]

    /// A result in place of `range` with no token to check (`SessionOutput.replace`: the selection a command worked on),
    /// inserted with its range, which the text input protocol has fields honor. Where the key that started the command
    /// marked the selected text in its own place (`selectionMarked`: an app that tells no field, WeChat), the field's
    /// selection is a caret after it since, and WeChat honours a range, an insert's or a mark's, only where it is what
    /// the field has selected now (PR #213's mark over the range went in at the caret, after the selected text). So while
    /// the field still has that text in that range and the caret right after it (kept across a field session: a kept
    /// draft restored there), it is selected again (`selectBackwards`, once per character), and once the field says so
    /// (`reselected`) the result goes in place of what is selected. Anywhere else it is inserted with its range as before,
    /// and where the field doesn't select the text in time too: at the caret, a selection that isn't it collapsed first
    /// (→), so no other text is taken out.
    @MainActor
    func replaceRange(_ text: String, range: Range<Int>?, in target: IMKTextInput?) {
        let range = range.map { NSRange(location: $0.lowerBound, length: $0.count) } ?? Self.notFound
        let marked = selectionMarked
        selectionMarked = nil
        guard let target, let marked, marked.range == range,
              target.selectedRange() == NSRange(location: NSMaxRange(range), length: 0),
              target.attributedSubstring(from: range)?.string == marked.text else {
            target?.insertText(text, replacementRange: range)
            return
        }
        selectBackwards(marked.text.count)
        let session = fieldSession
        Task { @MainActor [weak self] in
            let selected = await Self.reselected(range, in: target)
            guard let self, self.fieldSession == session else {
                log.notice("a result in place of the selection: not put in (another field had the focus by then)")
                return
            }
            if selected == range {
                target.insertText(text, replacementRange: Self.notFound)  // in place of what is selected: the range
            } else {
                log.notice("a result in place of the selection: the field didn't select it again; put in at the caret")
                target.insertText(text, replacementRange: range)
            }
        }
    }

    /// Until `target` selects `range` (Shift+← posted: the field moves as each key comes) or a moment has passed (half a
    /// second, looked at every 20 ms on the main run loop): what it selects then. A selection that isn't `range` is
    /// collapsed to its end (→) and waited for as a caret the same way, so what goes in then takes out nothing.
    @MainActor
    static func reselected(_ range: NSRange, in target: IMKTextInput) async -> NSRange {
        func selection(until done: (NSRange) -> Bool) async -> NSRange {
            for _ in 0..<25 where !done(target.selectedRange()) { try? await Task.sleep(nanoseconds: 20_000_000) }
            return target.selectedRange()
        }
        let selected = await selection { $0 == range }
        guard selected != range, selected.length > 0, selected.length != NSNotFound else { return selected }
        TerminalPaste.post(VirtualKey.right)
        return await selection { $0.length == 0 }
    }

    /// What of `text` goes in after `selection` and where (an empty range at its end): `SessionText.afterSelection`.
    static func afterSelection(_ text: String, _ selection: Composer.Selection) -> (String, NSRange)? {
        SessionText.afterSelection(text, selection).map { ($0.text, NSRange(location: $0.at, length: 0)) }
    }

    /// What a key would be marked with in `client` (`ChromiumApps.keyMark`), read through IMK.
    @MainActor
    static func keyMark(in client: IMKTextInput) -> ChromiumApps.KeyMark? {
        ChromiumApps.keyMark(caret: client.selectedRange(), read: { client.attributedSubstring(from: $0)?.string })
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
