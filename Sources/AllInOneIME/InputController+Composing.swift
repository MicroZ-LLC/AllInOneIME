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

    /// A key the rows took that puts nothing in (↓ ↑ → Esc, ⌃V opening clipboard history, a row that adds nothing: it is
    /// what was typed), in an app built on Chromium or Electron (`marksRow`): what is there marked in its own place and
    /// committed as it was once the key is done (`markRow`), so the page doesn't act on the key either (the harness: 229,
    /// its text as it was), as `ChromiumApps.keyMark` tells it. The selection itself (clipboard history opens with nothing
    /// composed, over a selection to replace: the caret is after it then, `pastedOver`); else the character before the
    /// caret, the token's last, whole (an emoji's surrogate pair, a letter with its accents); with nothing before the caret
    /// (an empty field, where clipboard history's panel shows: Slack's ↑ there edits the last message), a space marked at
    /// the caret and taken out again once the key is done (the harness: 229, nothing acted on, the field as it was). Where
    /// the field tells no caret or reads nothing back, nothing (said in the log, `what` the key): ⌃V doesn't open the panel
    /// there (`clipboardPanelFits`).
    @MainActor @discardableResult
    func markBeforeCaret(in client: IMKTextInput, for what: String) -> ChromiumApps.KeyMark? {
        let mark = Self.keyMark(in: client)
        switch mark {
        case let .selection(range, text)?:
            markRow(text, replacing: range, in: client, for: what + " over a selection")
        case let .character(range, text)?:
            markRow(text, replacing: range, in: client, for: what)
        case .space?:
            markRow(" ", replacing: nil, in: client, for: what + " at the field's start", takenOut: true)
        case nil:
            log.notice("\(what, privacy: .public) in a Chromium or Electron app: nothing marked (the field tells no caret, or doesn't read back what is there)")
        }
        return mark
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
    /// (`selection(of:)`) the result goes in place of what is selected; where it doesn't in time, `putInAfterWait`. Where
    /// the keys can't be posted, or the key being answered (`duringKey`: ⏎ picking the result; not a click on the panel,
    /// nor a result that comes later) reaches the app (`keysReach`: WeChat would send the message on it with nothing
    /// marked during it), PR #213's mark during the key instead: the result after the selected text, nothing taken out.
    /// Anywhere else it is inserted with its range as before. The task selecting it again, if one does, telling whether
    /// the result went in (a result typed out after it waits for it: `typeOut(_:into:after:)`).
    @MainActor @discardableResult
    func replaceRange(_ text: String, range: Range<Int>?, in target: IMKTextInput?, duringKey: Bool) -> Task<Bool, Never>? {
        let range = range.map { NSRange(location: $0.lowerBound, length: $0.count) } ?? Self.notFound
        let marked = selectionMarked
        selectionMarked = nil
        guard let target, let marked, marked.range == range,
              target.selectedRange() == NSRange(location: NSMaxRange(range), length: 0),
              target.attributedSubstring(from: range)?.string == marked.text else {
            target?.insertText(text, replacementRange: range)
            return nil
        }
        guard keysReach(target, duringKey: duringKey) else {
            markRow(text, replacing: range, in: target, for: "a result in place of the selection (no keys posted: after it)")
            return nil
        }
        let wait = Self.followWait(marked.text.count)
        selectBackwards(marked.text.count)
        let session = fieldSession
        return Task { @MainActor [weak self] in
            let selected = await Self.selection(of: target, within: wait) { $0 == range }
            guard let self, self.fieldSession == session else {
                log.notice("a result in place of the selection: not put in (another field had the focus by then)")
                return false
            }
            if selected == range {
                target.insertText(text, replacementRange: Self.notFound)  // in place of what is selected: the range
                return true
            }
            return await self.putInAfterWait(text, range: range, selected: selected, in: target, session: session, wait: wait)
        }
    }

    /// A result typed out (`SessionOutput.typeOut`) after the selection it replaces was taken out (`replacing`: the
    /// task of `replaceRange` selecting it again), only once that is done: typing while the Shift+← keys still come would
    /// mix the two. Not typed where the selection's text wasn't taken out after all, or another field has the focus now
    /// (said in the log). With nothing to wait for, typed out at once, as before.
    @MainActor
    func typeOut(_ text: String, into target: IMKTextInput, after replacing: Task<Bool, Never>?) {
        guard let replacing else { return typeOut(text, into: target) }
        let session = fieldSession
        Task { @MainActor [weak self] in
            let replaced = await replacing.value
            guard let self, replaced, self.fieldSession == session else {
                log.notice("a result to type out in place of the selection: not typed (the selection stayed, or the field lost the focus)")
                return
            }
            self.typeOut(text, into: target)
        }
    }

    /// A result whose field didn't select `range` again in time (`selected` then). At a caret (or where the field tells
    /// no selection: WeChat's empty box), inserted with the range as before: at the caret, nothing taken out. Where the
    /// field selects other text, never put in over it: that is collapsed to its end (→, only while the field's session
    /// and app are the ones the keys go to: `keysReach`), and the result goes in only once the field tells a caret; else
    /// it is dropped, said in the log, nothing deleted. Whether it went in.
    @MainActor
    private func putInAfterWait(_ text: String, range: NSRange, selected: NSRange, in target: IMKTextInput, session: Int,
                                wait: TimeInterval) async -> Bool {
        if selected.length != 0, selected.length != NSNotFound {
            guard fieldSession == session, keysReach(target) else {
                log.notice("a result in place of the selection: not put in (the field selects other text; its app isn't frontmost)")
                return false
            }
            TerminalPaste.post(VirtualKey.right)
            let collapsed = await Self.selection(of: target, within: wait) { $0.length == 0 }
            guard fieldSession == session, collapsed.length == 0 else {
                log.notice("a result in place of the selection: not put in (the field still selects other text, or lost the focus)")
                return false
            }
        }
        log.notice("a result in place of the selection: the field didn't select it again; put in at the caret")
        target.insertText(text, replacementRange: range)
        return true
    }

    /// How long a field is given to follow `count` keys posted to it (Shift+←, one per character: a long selection's
    /// take longer to come): half a second and 10 ms a key, at most 5 s.
    static func followWait(_ count: Int) -> TimeInterval { min(0.5 + 0.01 * Double(max(count, 0)), 5) }

    /// What `target` selects once `done` says so of it, or once `wait` has passed (looked at every 20 ms on the main run
    /// loop: the field moves as each posted key comes).
    @MainActor
    static func selection(of target: IMKTextInput, within wait: TimeInterval, until done: (NSRange) -> Bool) async -> NSRange {
        let deadline = Date().addingTimeInterval(wait)
        while !done(target.selectedRange()), Date() < deadline { try? await Task.sleep(nanoseconds: 20_000_000) }
        return target.selectedRange()
    }

    /// Whether keys posted now reach `target`'s field (`keysReachField` where a test moves its own field): Accessibility
    /// allowed (`AXIsProcessTrusted`, as the key tap needs: without it posted keys are dropped) and the field's app
    /// frontmost (a posted key goes to the app frontmost). `duringKey`: they would come while a key is answered, which
    /// must then have come from the key tap too (`atTap`), so the app never has it; one the app handed over reaches it
    /// (WeChat sends the message on ⏎). A click on the panel, or a result that comes later, answers no key.
    @MainActor
    func keysReach(_ target: IMKTextInput, duringKey: Bool = false) -> Bool {
        if let keysReachField { return keysReachField(target) }
        return (atTap || !duringKey) && AXIsProcessTrusted()
            && NSWorkspace.shared.frontmostApplication?.bundleIdentifier == target.bundleIdentifier()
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
