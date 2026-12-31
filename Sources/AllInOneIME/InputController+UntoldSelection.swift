import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor static var pressRight: @MainActor () -> Void = { TerminalPaste.post(VirtualKey.right) }

    @MainActor static var isInPageTerminal: @Sendable (_ app: String?) -> Bool = { app in
        guard let field = FocusedField.element(in: app) else { return false }
        var classes: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, "AXDOMClassList" as CFString, &classes) == .success else { return false }
        return (classes as? [String])?.contains("xterm-helper-textarea") == true
    }

    @MainActor static var watchClicks: @MainActor (_ clicked: @escaping @MainActor () -> Void) -> @MainActor () -> Void = { clicked in
        let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { _ in
            MainActor.assumeIsolated { clicked() }
        }
        return { monitor.map(NSEvent.removeMonitor) }
    }

    static let collapseWait: TimeInterval = 2

    @MainActor
    func typeOutResult(_ text: String, waits: Bool, duringKey: Bool, in target: IMKTextInput) -> Bool {
        let end = untoldSelectionEnd(in: target, key: false)
        if end != nil {
            log.notice("inserted at the caret, selection not told (typed out, \(text.utf16.count, privacy: .public) UTF-16 units)")
        }
        if !waits, end != nil, collapsesFirst(in: target, duringKey: duringKey) {
            onceSelectionCollapses(in: target) { $0.typeOut(text, into: target) }
            return true
        }
        onceReplaced(waits) { $0.typeOut(text, into: target, after: end) }
        return waits
    }

    @MainActor
    func putInAfter(_ text: String, end: NSRange, marking: Bool, in target: IMKTextInput) -> Bool {
        log.notice("inserted at the caret, selection not told (\(text.utf16.count, privacy: .public) UTF-16 units, during a key: \(marking, privacy: .public))")
        if collapsesFirst(in: target, duringKey: marking) {
            onceSelectionCollapses(in: target) { $0.putAtCaret(text, in: target) }
            return true
        }
        guard marking else {
            insert(text, into: target, replacing: end)
            return false
        }
        return put(text, KeyResultWay(text, range: end), range: end, in: target)
    }

    @MainActor
    private func collapsesFirst(in target: IMKTextInput, duringKey: Bool) -> Bool {
        placingApp(target).insertsOverItsSelection && keysReach(target, duringKey: duringKey)
    }

    @MainActor
    private func putAtCaret(_ text: String, in target: IMKTextInput) {
        if commit(text, isByKey: false).goesAsOneChange(in: placingApp(target)) {
            putAsOneChange(text, duringKey: false, in: target)
        } else {
            insert(text, into: target)
        }
    }

    @MainActor
    private func onceSelectionCollapses(in target: IMKTextInput, _ put: @escaping @MainActor (AllInOneIMEInputController) -> Void) {
        cancelPendingReplace("another result after the selection")
        let session = fieldSession, app = target.bundleIdentifier(), isInPageTerminal = Self.isInPageTerminal
        let clicks = ClicksSeen()
        let stopWatching = Self.watchClicks { clicks.any = true }
        placing.afterReplace = [put]
        placing.replacing = Task { @MainActor [weak self] in
            defer { stopWatching() }
            let inTerminal = await Task.detached { isInPageTerminal(app) }.value
            @MainActor func isSameField() -> Bool { self.map { $0.fieldSession == session && $0.keysReach(target) } == true && !clicks.any }
            var selected = target.selectedRange()
            if !inTerminal, !Task.isCancelled, isSameField(), selected.length > 0, selected.length != NSNotFound {
                Self.pressRight()
                selected = await Self.selection(of: target, within: Self.collapseWait) { $0.length == 0 || !isSameField() }
            }
            guard let self else { return }
            let isGivenUp = Task.isCancelled
            let isReady = !isGivenUp && isSameField() && (inTerminal || selected.length == 0)
            if !isGivenUp { self.endReplace(inserted: isReady) }
            guard !isReady, !isGivenUp || clicks.any, self.fieldSession == session else { return }
            self.showNotice(tr("没有放进去，选中的文字还在。请再试一次。", "Nothing was put in; the selected text is still there. Try again."), client: target)
        }
    }
}

@MainActor
private final class ClicksSeen {
    var any = false
}
