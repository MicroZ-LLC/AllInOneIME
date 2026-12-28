import AllInOneIMECore
import AllInOneIMEMac
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func composingKeyMarks(in target: IMKTextInput?) -> Bool {
        guard composer.draftInPanel else { return marksRow(in: target) }
        guard let target, FieldInfo(app: target.bundleIdentifier()).tellsNoField, draftKeyMark(in: target) != nil else {
            return false
        }
        return marksRow(in: target)
    }

    @MainActor
    var selectionKeyMark: (text: String, range: NSRange)? {
        guard !composer.selectionPending, let selection = composer.selection, let range = selection.range,
              (selection.text as NSString).length == range.count else { return nil }
        return (selection.text, NSRange(location: range.lowerBound, length: range.count))
    }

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

    @MainActor
    static func selectsNothing(_ selected: NSRange, in target: IMKTextInput) -> Bool {
        guard selected.location != NSNotFound, selected.length != NSNotFound, selected.length > 0 else { return true }
        guard selected.length <= FieldReading.maxSelection,
              let text = target.attributedSubstring(from: selected)?.string else { return false }
        return Composer.Selection.isNone(text)
    }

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
            if end != nil, CodeEditors.contains(target.bundleIdentifier()) {
                log.notice("a key that composes beside a selection a code editor doesn't tell: nothing marked, the selection kept")
                return
            }
            if end != nil { untoldSelection.markedAfter = true }
            markRow(" ", replacing: end, in: target, for: "a key that composes", takenOut: true)
        } else {
            markBeforeCaret(in: target, for: "a row put in by a key, adding nothing")
        }
    }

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

    @MainActor
    func commitText(_ text: String, marking: Bool, pastedOver: Bool, movesCaret: Bool = false, in target: IMKTextInput?) -> Bool {
        if pastedOver, let target, let range = takePastedOver(in: target) {
            if marking {
                markRow(text, replacing: range, in: target, for: "a row put in by a key over a selection")
            } else {
                insert(text, into: target, replacing: range)
            }
        } else if let target, let end = untoldSelectionEnd(in: target, key: false) {
            return putInAfter(text, end: end, marking: marking, in: target)
        } else if let target, putsAsOneChange(text, marking: marking, in: target) {
            return false
        } else if marking, let target, text.utf16.count < 2 {
            markRow(text, replacing: nil, in: target, for: "a row put in by a key")
        } else {
            if marking {
                log.notice("what a key put in, in a Chromium or Electron app: inserted during the key (\(text.utf16.count, privacy: .public) UTF-16 units: the page has the key as the input method's)")
            }
            if !movesCaret, let target { insertLines(text, into: target) } else { insert(text, into: target) }
        }
        return false
    }

    @MainActor
    var writesCommandWithoutSelection: Bool {
        composer.isComposing && composer.selection == nil && !composer.selectionPending && !composer.commandTrigger.isEmpty
            && composer.draft.hasPrefix(composer.commandTrigger)
    }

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

    @MainActor
    func typeOutResult(_ text: String, waits: Bool, in target: IMKTextInput) {
        let end = untoldSelectionEnd(in: target, key: false)
        if end != nil {
            log.notice("inserted at the caret, selection not told (typed out, \(text.utf16.count, privacy: .public) UTF-16 units)")
        }
        onceReplaced(waits) { $0.typeOut(text, into: target, after: end) }
    }

    @MainActor
    func noteUntoldSelection() {
        untoldSelection.command = writesCommandWithoutSelection
        untoldSelection.pending = composer.selectionPending
        clipboardWasShown = session.clipboardShown
        if !untoldSelection.command { untoldSelection.markedAfter = false }
    }

    @MainActor
    func putInAfter(_ text: String, end: NSRange, marking: Bool, in target: IMKTextInput) -> Bool {
        log.notice("inserted at the caret, selection not told (\(text.utf16.count, privacy: .public) UTF-16 units, during a key: \(marking, privacy: .public))")
        let wouldMarkOverTheSelection = CodeEditors.contains(target.bundleIdentifier()) && text.utf16.count > 1
        guard marking, !wouldMarkOverTheSelection else {
            insert(text, into: target, replacing: end)
            return false
        }
        return putInAfterKey(text, range: end, in: target)
    }

    @MainActor @discardableResult
    func replaceRange(_ text: String, range: Range<Int>?, in target: IMKTextInput?, duringKey: Bool, marking: Bool) -> Bool {
        cancelPendingReplace("another result in place of the selection")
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
            let replaced = marked == nil ? Self.replacedSelection(text, range: range, in: target) : nil
            insertInPlace(text, of: range, in: target)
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
        pendingReplace = Task { @MainActor [weak self] in
            let selected = await Self.selection(of: target, within: wait) { $0 == range }
            guard let self, !Task.isCancelled else { return }
            guard self.fieldSession == session else {
                log.notice("a result in place of the selection: not put in (another field had the focus by then)")
                return self.endReplace(inserted: false)
            }
            var inserted = selected == range
            if inserted {
                target.insertText(text, replacementRange: Self.notFound)
            } else {
                inserted = await self.putInAfterWait(text, range: range, selected: selected, in: target, session: session, wait: wait)
                guard !Task.isCancelled else { return }
            }
            self.endReplace(inserted: inserted)
        }
        return true
    }

    @MainActor
    private func insertInPlace(_ text: String, of range: NSRange, in target: IMKTextInput) {
        if !text.isEmpty, range.length > 0, replacesAsOneChange(range, with: text, in: target) {
            markRow(" ", replacing: range, in: target, for: "a result in place of a code editor's selection", thenPutting: text)
            return commitRow()
        }
        target.insertText(text, replacementRange: range)
        guard range.location != NSNotFound, let app = target.bundleIdentifier(), chromiumApp(app), !FieldInfo(app: app).tellsNoField else { return }
        let session = fieldSession
        ResultCaret.placeAfter(text, in: app, wakesTree: wakesTree(app)) { [weak self] in self?.fieldSession == session }
    }

    @MainActor
    func undoesTypedTextByWord(_ target: IMKTextInput) -> Bool {
        let app = target.bundleIdentifier()
        return CodeEditors.contains(app) && chromiumApp(app)
    }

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

    @MainActor
    private func clearDuringKey(_ range: NSRange, in target: IMKTextInput, atCaret: Bool, then result: String? = nil) -> Bool {
        let inPlace = !atCaret && range.location != NSNotFound
        let there = inPlace && range.length <= FieldReading.maxSelection ? target.attributedSubstring(from: range)?.string : nil
        let read = there.flatMap { $0.isEmpty ? nil : $0 }
        let keeps = result != nil && read.map { ($0 as NSString).length == range.length } == true
        let replaced = keeps ? result.flatMap { Self.replacedSelection($0, range: range, in: target) } : nil
        if keeps, let result, replacesAsOneChange(range, with: result, in: target) {
            markRow(" ", replacing: range, in: target, for: "a key that puts a result in place of a code editor's selection", thenPutting: result)
            if let replaced { learnIfNotReplaced(result, replaced, in: target) }
            return false
        }
        let what = result != nil ? "a key that puts a result in place of the selection, or after it"
            : atCaret ? "a key that types a result out after the selection" : "a key that types a result out in place of the selection"
        markRow(read ?? " ", replacing: inPlace ? range : nil, in: target, for: what, takenOut: !keeps)
        afterReplace = []
        if let result {
            let at = keeps || range.length == 0 ? range : Self.notFound
            afterReplace?.append { controller in
                controller.insertInPlace(result, of: at, in: target)
                if let replaced { controller.learnIfNotReplaced(result, replaced, in: target) }
            }
        }
        let session = fieldSession
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.commitRow()
            self.endReplace(inserted: self.fieldSession == session)
        }
        return true
    }

    @MainActor
    func onceReplaced(_ waits: Bool, _ then: @escaping @MainActor (AllInOneIMEInputController) -> Void) {
        if waits, afterReplace != nil { afterReplace?.append(then) } else { then(self) }
    }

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

    @MainActor @discardableResult
    func cancelPendingReplace(_ why: StaticString) -> Bool {
        guard let task = pendingReplace else { return false }
        task.cancel()
        (pendingReplace, afterReplace) = (nil, nil)
        log.notice("a result in place of the selection: given up (\(why, privacy: .public)); nothing put in, the text kept")
        return true
    }

    @MainActor
    func keyWhileReplacing(_ event: NSEvent) -> Bool? {
        guard pendingReplace != nil else { return nil }
        let shiftOnly = Self.modifiers(event.modifierFlags).subtracting(.capsLock) == .shift
        if event.keyCode == VirtualKey.left, shiftOnly { return false }
        cancelPendingReplace("a key")
        return event.keyCode == VirtualKey.escape ? true : nil
    }

    @MainActor
    static func replacedSelection(_ text: String, range: NSRange, in target: IMKTextInput) -> Composer.Selection? {
        guard !text.isEmpty, range.length > 0, range.length <= FieldReading.maxSelection, let span = Self.range(range),
              !FieldInfo(app: target.bundleIdentifier()).tellsNoField,
              let there = target.attributedSubstring(from: range)?.string, !there.isEmpty else { return nil }
        return Composer.Selection(text: there, range: span)
    }

    static let replacementChecks: [TimeInterval] = [0.3, 1]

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

    static func followWait(_ count: Int) -> TimeInterval { min(0.5 + 0.01 * Double(max(count, 0)), 5) }

    @MainActor
    static func selection(of target: IMKTextInput, within wait: TimeInterval, until done: (NSRange) -> Bool) async -> NSRange {
        let deadline = Date().addingTimeInterval(wait)
        while !done(target.selectedRange()), Date() < deadline, !Task.isCancelled { try? await Task.sleep(nanoseconds: 20_000_000) }
        return target.selectedRange()
    }

    @MainActor
    func keysReach(_ target: IMKTextInput, duringKey: Bool = false) -> Bool {
        if let keysReachField { return keysReachField(target) }
        return (atTap || !duringKey) && AXIsProcessTrusted()
            && NSWorkspace.shared.frontmostApplication?.bundleIdentifier == target.bundleIdentifier()
    }

    @MainActor
    static func keyMark(in client: IMKTextInput) -> ChromiumApps.KeyMark? {
        ChromiumApps.keyMark(caret: client.selectedRange(), read: { client.attributedSubstring(from: $0)?.string })
    }

    @MainActor
    func marksRow(in client: IMKTextInput?) -> Bool {
        guard !atTap, let client, !hasMarkedText else { return false }
        let app = client.bundleIdentifier()
        guard !Self.isTerminal(app: app), chromiumApp(app) else { return false }
        KeyGuard.shared.markedInstead()
        return true
    }
}

struct UntoldSelection {
    var command = false
    var pending = false
    var markedAfter = false
}
