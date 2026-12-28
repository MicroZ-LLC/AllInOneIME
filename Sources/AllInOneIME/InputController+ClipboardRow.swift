import AllInOneIMECore
import AllInOneIMEMac
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func clipboardPanelFits(in client: IMKTextInput?) -> Bool {
        guard let client, marksRow(in: client) else { return true }
        guard Self.keyMark(in: client) != nil else {
            log.notice("⌃V in a Chromium or Electron app: no clipboard history here (the field tells no caret, or doesn't read back what is there)")
            return false
        }
        return true
    }

    @MainActor
    func takePastedOver(in client: IMKTextInput) -> NSRange? {
        guard let over = pastedOver else { return nil }
        pastedOver = nil
        let caret = client.selectedRange()
        guard over.fieldSession == fieldSession, caret.location == NSMaxRange(over.range), caret.length == 0,
              client.attributedSubstring(from: over.range)?.string == over.text else {
            log.notice("a row of clipboard history: the selection its panel opened over changed since; at the caret instead")
            return nil
        }
        return over.range
    }

    @MainActor
    func insertLines(_ text: String, into target: IMKTextInput) {
        guard text.contains(where: \.isNewline), !services.secureInputActive(), let app = target.bundleIdentifier(), chromiumApp(app),
              !CodeEditors.contains(app), !Self.isTerminal(target), !FieldInfo(app: app).tellsNoField else {
            return insert(text, into: target)
        }
        commitRow()
        let (start, session) = (target.selectedRange().location, fieldSession)
        insert(text, into: target)
        guard start != NSNotFound else { return }
        LinesCaret(inserted: text, app: app, wakesTree: wakesTree(app), client: target, start: start,
                   isSameField: { [weak self] in self?.fieldSession == session }).follow()
    }

    @MainActor
    func putsAsOneChange(_ text: String, marking: Bool, in target: IMKTextInput) -> Bool {
        let isHistoryRow = clipboardWasShown && !session.clipboardShown
        guard undoesTypedTextByWord(target), text.utf16.count > 1, !Composer.actsInTerminal(text),
              isHistoryRow || text.contains(where: \.isWhitespace) else { return false }
        commitRow()
        markRow(" ", replacing: nil, in: target, for: "text put in a code editor as one change", thenPutting: text)
        if !marking { commitRow() }
        return true
    }

    @MainActor
    func replacesAsOneChange(_ range: NSRange, with text: String, in target: IMKTextInput) -> Bool {
        guard undoesTypedTextByWord(target), target.selectedRange() == range else { return false }
        return !Composer.actsInTerminal(text) || !holdsOnlyItsSelection(range, in: target)
    }

    @MainActor
    private func holdsOnlyItsSelection(_ range: NSRange, in target: IMKTextInput) -> Bool {
        guard range.location == 0 else { return false }
        let beyond = target.attributedSubstring(from: NSRange(location: 0, length: range.length + 1))
        return beyond.map { $0.length <= range.length } ?? true
    }

    static func moveCaret(_ outputs: [SessionOutput]) -> Bool {
        outputs.contains { if case .moveCaret = $0 { true } else { false } }
    }
}
