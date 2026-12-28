import AllInOneIMEMac
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor static var pressRight: @MainActor () -> Void = { TerminalPaste.post(VirtualKey.right) }

    static let collapseWait: TimeInterval = 2

    @MainActor
    func typeOutResult(_ text: String, waits: Bool, duringKey: Bool, in target: IMKTextInput) -> Bool {
        let end = untoldSelectionEnd(in: target, key: false)
        if end != nil {
            log.notice("inserted at the caret, selection not told (typed out, \(text.utf16.count, privacy: .public) UTF-16 units)")
        }
        if !waits, end != nil, insertsOverItsSelection(target), keysReach(target, duringKey: duringKey) {
            onceSelectionCollapses(in: target) { $0.typeOut(text, into: target) }
            return true
        }
        onceReplaced(waits) { $0.typeOut(text, into: target, after: end) }
        return waits
    }

    @MainActor
    func putInAfter(_ text: String, end: NSRange, marking: Bool, in target: IMKTextInput) -> Bool {
        log.notice("inserted at the caret, selection not told (\(text.utf16.count, privacy: .public) UTF-16 units, during a key: \(marking, privacy: .public))")
        if insertsOverItsSelection(target), keysReach(target, duringKey: marking) {
            onceSelectionCollapses(in: target) { controller in
                if !controller.putsAsOneChange(text, marking: false, in: target) { controller.insert(text, into: target) }
            }
            return true
        }
        guard marking else {
            insert(text, into: target, replacing: end)
            return false
        }
        return putInAfterKey(text, range: end, in: target)
    }

    @MainActor
    private func insertsOverItsSelection(_ target: IMKTextInput) -> Bool { CodeEditors.contains(target.bundleIdentifier()) }

    @MainActor
    private func onceSelectionCollapses(in target: IMKTextInput, _ put: @escaping @MainActor (AllInOneIMEInputController) -> Void) {
        cancelPendingReplace("another result after the selection")
        let session = fieldSession
        afterReplace = [put]
        Self.pressRight()
        pendingReplace = Task { @MainActor [weak self] in
            let selected = await Self.selection(of: target, within: Self.collapseWait) { $0.length == 0 }
            guard let self, !Task.isCancelled else { return }
            self.endReplace(inserted: self.fieldSession == session && selected.length == 0)
        }
    }
}
