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
    /// Brave put it back); of a command written on no selection read where the field tells text selected, the space
    /// after it (`untoldSelectionEnd`): marked text with no range takes the place of what is selected; of a command
    /// written on the selection, what `draftKeyMark` says. A row that adds nothing: what is before the caret, marked in
    /// its place (`markBeforeCaret`).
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
            let end = untoldSelectionEnd(in: target, key: true)
            if end != nil { untoldSelection.markedAfter = true }
            markRow(" ", replacing: end, in: target, for: "a key that composes", takenOut: true)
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

    /// What the session commits (`SessionOutput.commit`) in `target`. A row of clipboard history's panel (`pastedOver`:
    /// no panel shown by these outputs before it) in place of the selection it opened over (`takePastedOver`); what a
    /// command written on no selection read puts in, after what the field may still select (`untoldSelectionEnd`);
    /// anywhere else inserted, with no range. `marking` (`rowByKey`, `marksRow`): during a key an app built on Chromium or
    /// Electron would act on with nothing marked during it, a single UTF-16 unit is marked during the key (`markRow`), a
    /// longer text inserted with no range keeps the key from the page itself. Whether it goes in later (`putInAfter`).
    @MainActor
    func commitText(_ text: String, marking: Bool, pastedOver: Bool, in target: IMKTextInput?) -> Bool {
        if pastedOver, let target, let range = takePastedOver(in: target) {
            // A row of clipboard history's panel in place of the selection it opened over, marked during its key.
            if marking {
                markRow(text, replacing: range, in: target, for: "a row put in by a key over a selection")
            } else {
                insert(text, into: target, replacing: range)
            }
        } else if let target, let end = untoldSelectionEnd(in: target, key: false) {
            return putInAfter(text, end: end, marking: marking, in: target)
        } else if marking, let target, text.utf16.count < 2 {
            markRow(text, replacing: nil, in: target, for: "a row put in by a key")
        } else {
            if marking {
                log.notice("what a key put in, in a Chromium or Electron app: inserted during the key (\(text.utf16.count, privacy: .public) UTF-16 units: the page has the key as the input method's)")
            }
            insert(text, into: target)
        }
        return false
    }

    /// Whether a command is written (the draft starts with the command trigger, its results up or not) on no selection
    /// read (`Composer.selection`: none told through IMK or by Accessibility, or none to be read there). Not while the
    /// selection is still read after the key (`selectionPending`): it may come with one (`UntoldSelection.pending`).
    @MainActor
    var writesCommandWithoutSelection: Bool {
        composer.isComposing && composer.selection == nil && !composer.selectionPending && !composer.commandTrigger.isEmpty
            && composer.draft.hasPrefix(composer.commandTrigger)
    }

    /// Where what a command written on no selection read puts in goes (`writesCommandWithoutSelection`, now or as the
    /// outputs done last left it: `untoldSelection`; one whose selection was being read then, settled with none since:
    /// `UntoldSelection.pending`), in an app built on Chromium or Electron (`chromiumApp`), whose
    /// field has text selected that no one read (Obsidian's asleep tree, its IMK client telling none): the end of what
    /// the field tells selected, as an empty range, so that nothing of it is taken out (text put in, or marked, with no
    /// range takes the place of what is selected: a snippet's `****` took `hello`'s). Only where the field tells text
    /// selected, not nothing but blanks (`selectsNothing`: Slack's empty message box tells "\n" selected, which a command
    /// there takes the place of, as before, rather than go in after a line break); for what ends the command (not a
    /// `key` of it), also at the caret a key of it left after that text (`UntoldSelection.markedAfter`). Nil anywhere
    /// else (a command on no selection goes in as before): where the field tells no range, and in an app that tells no
    /// field (`FieldInfo.tellsNoField`: WeChat, whose keys of a command mark as `draftKeyMark` says).
    @MainActor
    func untoldSelectionEnd(in target: IMKTextInput, key: Bool) -> NSRange? {
        let app = target.bundleIdentifier()
        let untold = untoldSelection.command || (untoldSelection.pending && !composer.selectionPending)
        guard untold || writesCommandWithoutSelection, chromiumApp(app), !FieldInfo(app: app).tellsNoField,
              !Self.isTerminal(target) else { return nil }
        let range = target.selectedRange()
        guard range.location != NSNotFound, range.length != NSNotFound else { return nil }
        guard range.length > 0 else { return !key && untoldSelection.markedAfter ? range : nil }
        return Self.selectsNothing(range, in: target) ? nil : NSRange(location: NSMaxRange(range), length: 0)
    }

    /// A result typed out (`SessionOutput.typeOut`) in `target`, once a result in place of the selection is in (`waits`:
    /// `onceReplaced`). What a command written on no selection read types out starts after what the field may still
    /// select (`untoldSelectionEnd`, as `commitText` puts it in), its first character put in with that range: typed
    /// with none, it would take the place of the selected text.
    @MainActor
    func typeOutResult(_ text: String, waits: Bool, in target: IMKTextInput) {
        let end = untoldSelectionEnd(in: target, key: false)
        if end != nil {
            log.notice("inserted at the caret, selection not told (typed out, \(text.utf16.count, privacy: .public) UTF-16 units)")
        }
        onceReplaced(waits) { $0.typeOut(text, into: target, after: end) }
    }

    /// What `untoldSelection` keeps once the outputs are done (`apply`): whether a command is written on no selection
    /// read now, or on one still read after its key; once none is, nothing of the one before.
    @MainActor
    func noteUntoldSelection() {
        untoldSelection.command = writesCommandWithoutSelection
        untoldSelection.pending = composer.selectionPending
        if !untoldSelection.command { untoldSelection.markedAfter = false }
    }

    /// What a command written on no selection read puts in (`SessionOutput.commit`), at `end`, after what the field may
    /// still select (`untoldSelectionEnd`), never in its place. During a key the page would act on with nothing marked
    /// during it (`marking`, `marksRow`: ⏎ would put a line break in Obsidian's note, or send Slack's message), a space is
    /// marked there during the key, and the result goes in with the range once the key is done (`putInAfterKey`); else
    /// it goes in with the range now. Only how long it is is logged. Whether the result goes in later.
    @MainActor
    func putInAfter(_ text: String, end: NSRange, marking: Bool, in target: IMKTextInput) -> Bool {
        log.notice("inserted at the caret, selection not told (\(text.utf16.count, privacy: .public) UTF-16 units, during a key: \(marking, privacy: .public))")
        guard marking else {
            insert(text, into: target, replacing: end)
            return false
        }
        return putInAfterKey(text, range: end, in: target)
    }

    /// A result in place of `range` with no token to check (`SessionOutput.replace`: the selection a command worked on),
    /// inserted with its range, which the text input protocol has fields honor; a field that doesn't take it there is
    /// learned (`learnIfNotReplaced`). Where the key that started the command marked the selected text in its own place
    /// (`selectionMarked`: an app that tells no field, WeChat), the field's selection is a caret after it since, and
    /// WeChat honours a range, an insert's or a mark's, only where it is what the field has selected now (PR #213's mark
    /// over the range went in at the caret, after the selected text). So while the field still has that text in that
    /// range and the caret right after it (kept across a field session: a kept draft restored there), it is selected
    /// again (`selectBackwards`, once per character), and once the field says so (`selection(of:)`) the result goes in
    /// place of what is selected; where it doesn't in time, `putInAfterWait`; given up on a click, Esc, a key or the focus
    /// moving meanwhile (`pendingReplace`, `cancelPendingReplace`). Where the keys can't be posted, or the key being
    /// answered (`duringKey`: ⏎ picking the result; not a click on the panel, nor a result that comes later) reaches the
    /// app (`keysReach`: WeChat would send the message on it with nothing marked during it), PR #213's mark during the
    /// key instead: the result after the selected text, nothing taken out. Anywhere else it is inserted with its range as
    /// before. During a key that has to be kept from the app with marked text (`marking`, `marksRow`: ⏎ Slack's page or
    /// WeChat hands over, with a result in the selection's place or after it, `{15, 0}`), an insert with a range goes in
    /// as it comes and the page gets the key (Slack and WeChat send the message): in WeChat, a space marked at the caret
    /// after it during the key and taken out once the key is done, as for a key that composes there; anywhere else the
    /// result goes in once the key is done (`putInAfterKey`). The result itself is never marked (a long one, lines and
    /// all, as a page's composition). A click on the panel, or a result that comes later, answers no key: nothing marked.
    /// Nothing in its place (a result typed out after it) during such a key: `clearDuringKey`. Whether the result goes in
    /// later: what follows it in the session's outputs waits for it then (`onceReplaced`).
    @MainActor @discardableResult
    func replaceRange(_ text: String, range: Range<Int>?, in target: IMKTextInput?, duringKey: Bool, marking: Bool) -> Bool {
        cancelPendingReplace("another result in place of the selection")
        // A command on a selection read: what follows in these outputs (its result typed out) never goes after what the
        // field still tells selected, the text this takes out (an Electron app's field puts an insert in a moment later).
        untoldSelection = UntoldSelection()
        let range = range.map { NSRange(location: $0.lowerBound, length: $0.count) } ?? Self.notFound
        let marked = selectionMarked
        selectionMarked = nil
        guard let target else { return false }
        guard let marked, marked.range == range,
              target.selectedRange() == NSRange(location: NSMaxRange(range), length: 0),
              target.attributedSubstring(from: range)?.string == marked.text else {
            if marking, text.isEmpty || !FieldInfo(app: target.bundleIdentifier()).tellsNoField {
                return putInAfterKey(text, range: range, in: target)
            }
            // Never where the selection was the one the key that started the command marked (`selectionMarked`).
            let replaced = marked == nil ? Self.replacedSelection(text, range: range, in: target) : nil
            target.insertText(text, replacementRange: range)
            if marking {
                let what = "a key that puts a result in place of the selection, or after it, at the caret"
                markRow(" ", replacing: nil, in: target, for: what, takenOut: true)
            }
            if let replaced { learnIfNotReplaced(text, replaced, in: target) }
            return false
        }
        guard keysReach(target, duringKey: duringKey) else {
            if text.isEmpty { return marking && clearDuringKey(range, in: target, atCaret: true) }
            markRow(text, replacing: range, in: target, for: "a result in place of the selection (no keys posted: after it)")
            return false
        }
        let wait = Self.followWait(marked.text.count)
        selectBackwards(marked.text.count)
        let session = fieldSession
        afterReplace = []
        // Kept at once, before the field is first looked at: a click, Esc, a key, the focus moving give it up from here on.
        pendingReplace = Task { @MainActor [weak self] in
            let selected = await Self.selection(of: target, within: wait) { $0 == range }
            guard let self, !Task.isCancelled else { return }  // given up (`cancelPendingReplace`): nothing in
            guard self.fieldSession == session else {
                log.notice("a result in place of the selection: not put in (another field had the focus by then)")
                return self.endReplace(inserted: false)
            }
            var inserted = selected == range
            if inserted {
                target.insertText(text, replacementRange: Self.notFound)  // in place of what is selected: the range
            } else {
                inserted = await self.putInAfterWait(text, range: range, selected: selected, in: target, session: session, wait: wait)
                guard !Task.isCancelled else { return }
            }
            self.endReplace(inserted: inserted)
        }
        return true
    }

    /// A result in place of `range` (`replaceRange`) during a key an app built on Chromium or Electron would act on with
    /// nothing marked during it (`marksRow`: Slack sends the message on ⏎), but in an app that tells no field (WeChat:
    /// `replaceRange`'s space at the caret). Never inserted with its range during the key (it goes in as it comes, and the
    /// page gets the key), nor anything marked at a place worked out from where the result should have gone: a field that
    /// puts it elsewhere (after the selected text: `learnIfNotReplaced`) or changes it on the way in (a line break dropped
    /// or made another) would have its own text marked over and lost. So the selected text itself, read just before, is
    /// marked in its own place during the key and committed as it was, and the result goes in with its range once the key
    /// is done (`clearDuringKey`). With no range (a selection read by Accessibility), the result goes in during the key
    /// with none, which keeps the key from the page from two UTF-16 units on; a single unit is marked at the caret and
    /// committed once the key is done, as a row a key puts in is (`markRow`). Nothing (a result typed out after it):
    /// `clearDuringKey`. Whether the result goes in later.
    @MainActor
    private func putInAfterKey(_ text: String, range: NSRange, in target: IMKTextInput) -> Bool {
        guard !text.isEmpty else { return clearDuringKey(range, in: target, atCaret: false) }
        guard range.location == NSNotFound else { return clearDuringKey(range, in: target, atCaret: false, then: text) }
        if text.utf16.count < 2 {
            markRow(text, replacing: nil, in: target, for: "a key that puts a result in place of what is selected")
        } else {
            target.insertText(text, replacementRange: Self.notFound)
        }
        return false
    }

    /// Nothing in place of `range` (a result typed out after it: `SessionOutput.typeOut`) during a key an app built on
    /// Chromium or Electron would act on with nothing marked during it (`marksRow`: WeChat sends the message on ⏎, Slack
    /// too), as an empty insert or an empty mark alone leaves it. Something is marked instead, and taken out once the key
    /// is done (`markRow`), the result typed out only then (`afterReplace`): the selected text itself in its own place
    /// (committed as it was where it isn't taken out, nothing of it lost), or a space there where it doesn't read back,
    /// which taking it out takes the selection out with; `atCaret` (WeChat without the keys that select the text again:
    /// its field selects a caret after it, and nothing of it can be taken out there), a space at the caret, the result
    /// typed out after the selected text, as PR #213 puts it in. `then`, a result to put in with the range
    /// (`putInAfterKey`): the selected text, read whole, is committed as it was, not taken out, and the result goes in
    /// with its range first thing once the key is done, the field read back as before (`learnIfNotReplaced`); where it
    /// doesn't read back whole, the space there is taken out with the selection, and the result goes in at the caret
    /// then (with the range where it is empty: after the selection, nothing taken out). True.
    @MainActor
    private func clearDuringKey(_ range: NSRange, in target: IMKTextInput, atCaret: Bool, then result: String? = nil) -> Bool {
        let inPlace = !atCaret && range.location != NSNotFound
        let there = inPlace && range.length <= FieldReading.maxSelection ? target.attributedSubstring(from: range)?.string : nil
        let read = there.flatMap { $0.isEmpty ? nil : $0 }
        // Only text read back whole, all of the range, is committed again in its place: nothing of the field's lost.
        let keeps = result != nil && read.map { ($0 as NSString).length == range.length } == true
        let replaced = keeps ? result.flatMap { Self.replacedSelection($0, range: range, in: target) } : nil
        let what = result != nil ? "a key that puts a result in place of the selection, or after it"
            : atCaret ? "a key that types a result out after the selection" : "a key that types a result out in place of the selection"
        markRow(read ?? " ", replacing: inPlace ? range : nil, in: target, for: what, takenOut: !keeps)
        afterReplace = []
        if let result {
            let at = keeps || range.length == 0 ? range : Self.notFound
            afterReplace?.append { controller in
                target.insertText(result, replacementRange: at)
                if let replaced { controller.learnIfNotReplaced(result, replaced, in: target) }
            }
        }
        let session = fieldSession
        // After `markRow`'s own commit, queued first: the mark is taken out (or committed as it was) by then.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.commitRow()
            self.endReplace(inserted: self.fieldSession == session)
        }
        return true
    }

    /// `then` once the result in place of the selection is in, where one is still going in (`waits`: `replaceRange` said
    /// so, `afterReplace`): typing it out, a snippet's caret, in the order the session said them; else at once. Dropped
    /// where the result doesn't go in (`endReplace`).
    @MainActor
    func onceReplaced(_ waits: Bool, _ then: @escaping @MainActor (AllInOneIMEInputController) -> Void) {
        if waits, afterReplace != nil { afterReplace?.append(then) } else { then(self) }
    }

    /// The result in place of the selection is in (`inserted`), or isn't going in: what waits for it (`afterReplace`)
    /// is done now, or dropped (said in the log).
    @MainActor
    func endReplace(inserted: Bool) {
        let then = afterReplace ?? []
        (pendingReplace, afterReplace) = (nil, nil)
        guard inserted else {
            if !then.isEmpty { log.notice("a result to type out in place of the selection: not typed (the selection stayed, or the field lost the focus)") }
            return
        }
        for step in then { step(self) }
    }

    /// A result waiting for WeChat's field to select the text again (`pendingReplace`) given up, `why`: a click in the
    /// field, the app asking for what is composed, Esc, another key, the focus moving, typing out stopped. Nothing goes
    /// in and nothing is typed out; the text stays (selected, once the keys posted for it come). Whether one waited.
    @MainActor @discardableResult
    func cancelPendingReplace(_ why: StaticString) -> Bool {
        guard let task = pendingReplace else { return false }
        task.cancel()
        (pendingReplace, afterReplace) = (nil, nil)
        log.notice("a result in place of the selection: given up (\(why, privacy: .public)); nothing put in, the text kept")
        return true
    }

    /// A key down handed over while a result waits for WeChat's field to select the text again (`pendingReplace`): the
    /// result given up (`cancelPendingReplace`), Esc taken with it (true), any other key answered as usual (nil). Never by
    /// Shift+← alone, one of those posted for the result (`selectBackwards`) that WeChat handed over too late to be known
    /// as ours (`PostedKeys.window`, `TerminalPaste.isOurs`): it goes on to the field (false), which selects a character
    /// back with it. Nil where nothing waits.
    @MainActor
    func keyWhileReplacing(_ event: NSEvent) -> Bool? {
        guard pendingReplace != nil else { return nil }
        let shiftOnly = Self.modifiers(event.modifierFlags).subtracting(.capsLock) == .shift
        if event.keyCode == VirtualKey.left, shiftOnly { return false }
        cancelPendingReplace("a key")
        return event.keyCode == VirtualKey.escape ? true : nil
    }

    /// The selection `text` is to replace (`range`, what `target` has there now), where whether the field took it can be
    /// told (`learnIfNotReplaced`): text in a range, not an app that tells no field (WeChat, whose result after the
    /// selection comes of the input method's own path), and a result there is. Nil anywhere else.
    @MainActor
    static func replacedSelection(_ text: String, range: NSRange, in target: IMKTextInput) -> Composer.Selection? {
        guard !text.isEmpty, range.length > 0, range.length <= FieldReading.maxSelection, let span = Self.range(range),
              !FieldInfo(app: target.bundleIdentifier()).tellsNoField,
              let there = target.attributedSubstring(from: range)?.string, !there.isEmpty else { return nil }
        return Composer.Selection(text: there, range: span)
    }

    /// How long after a result went in place of the selection its field is read back, and again: a browser tells its text
    /// late, so only what it says both times counts.
    static let replacementChecks: [TimeInterval] = [0.3, 1]

    /// Remembers the app (`LearnedShared`) when its field didn't take `text` in place of `selection`, read back at each of
    /// `replacementChecks` in the same field session (`SessionText.selectionNotReplaced`: the selection's text still
    /// where it was, the result not in its place, as a field that puts it in after the selected text has it): its
    /// selection isn't used again, as an app that can't take a typo back gets none (Privacy → Learned… lists it).
    @MainActor
    func learnIfNotReplaced(_ text: String, _ selection: Composer.Selection, in target: IMKTextInput) {
        let app = target.bundleIdentifier() ?? "", session = fieldSession
        guard !app.isEmpty else { return }
        Task { @MainActor [weak self] in
            var waited: TimeInterval = 0
            for check in Self.replacementChecks {
                try? await Task.sleep(nanoseconds: UInt64((check - waited) * 1_000_000_000))
                waited = check
                guard self?.fieldSession == session else { return }
                let notReplaced = SessionText.selectionNotReplaced(selection, by: text) { range in
                    target.attributedSubstring(from: NSRange(location: range.lowerBound, length: range.count))?.string
                }
                guard notReplaced == true else { return }
            }
            guard LearnedShared.store.turnSelectionOff(in: app) else { return }
            log.error("\(app, privacy: .public) didn't take a result in place of the selection; its selection isn't used there again")
        }
    }

    /// A result whose field didn't select `range` again in time (`selected` then). At a caret (or where the field tells
    /// no selection: WeChat's empty box), inserted with the range as before: at the caret, nothing taken out. Where the
    /// field selects other text, never put in over it: that is collapsed to its end (→, only while the field's session
    /// and app are the ones the keys go to: `keysReach`), and the result goes in only once the field tells a caret; else
    /// it is dropped, said in the log, nothing deleted; nothing either once it is given up (`cancelPendingReplace`).
    /// Whether it went in.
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
            guard !Task.isCancelled else { return false }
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
    /// loop: the field moves as each posted key comes), or at once when the task is cancelled (`cancelPendingReplace`).
    @MainActor
    static func selection(of target: IMKTextInput, within wait: TimeInterval, until done: (NSRange) -> Bool) async -> NSRange {
        let deadline = Date().addingTimeInterval(wait)
        while !done(target.selectedRange()), Date() < deadline, !Task.isCancelled { try? await Task.sleep(nanoseconds: 20_000_000) }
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

/// A command written on no selection read (`AllInOneIMEInputController.writesCommandWithoutSelection`) as the outputs
/// done last left it, and whether a key of it marked after text its field told selected, which no one read
/// (`untoldSelectionEnd`): the field's caret is right after that text since, where what ends the command goes. `pending`:
/// one whose selection was still read after its key then (`Composer.selectionPending`), a key parked for the read; once
/// it is settled with none, what that key puts in goes as for one written on no selection read. Read with one, the
/// result goes in its place (`SessionOutput.replace`), which resets all this: nothing after it in the same outputs (the
/// result typed out) goes after what the field may still tell selected for a moment, the text just taken out.
struct UntoldSelection {
    var command = false
    var pending = false
    var markedAfter = false
}
