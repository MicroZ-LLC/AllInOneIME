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
    func pastesLines(_ text: String, marking: Bool, in target: IMKTextInput) -> Bool {
        guard text.contains(where: \.isNewline), miscountsLineBreaks(target), composer.voice == .off, !composer.isComposing,
              services.clipboardHistory.canPassPasteKey(), canPasteInTerminal() else { return false }
        if let way = UserDefaults.standard.string(forKey: "linesTrial"), way != "paste" { return triesLines(text, way, marking: marking, in: target) }
        if marking, markBeforeCaret(in: target, for: "text with line breaks, pasted") == nil { return false }
        let (paste, session, held) = (pasteInTerminal, fieldSession, MainThreadBox(target))
        Task { @MainActor [weak self] in
            self?.commitRow()
            let pasted = await paste(text)
            log.notice("text with line breaks: \(pasted.map { $0 ? "pasted" : "inserted, the clipboard can't be kept" } ?? "not pasted, another app came to the front", privacy: .public)")
            guard pasted == false, let self, self.fieldSession == session else { return }
            self.insert(text, into: held.value)
        }
        return true
    }

    @MainActor
    private func triesLines(_ text: String, _ way: String, marking: Bool, in target: IMKTextInput) -> Bool {
        let caret = target.selectedRange()
        log.notice("trial of lines: \(way, privacy: .public), marking \(marking, privacy: .public), caret \(caret.location, privacy: .public)+\(caret.length, privacy: .public)")
        commitRow()
        switch way {
        case "whole": markRow(text, replacing: nil, in: target, for: "trial of lines")
        case "space": markRow(" ", replacing: nil, in: target, for: "trial of lines", thenPutting: text)
        case "range":
            insert(text, into: target, replacing: NSRange(location: NSMaxRange(caret), length: 0))
            return true
        default: return false
        }
        if !marking { commitRow() }
        return true
    }

    @MainActor
    func putsAsOneChange(_ text: String, marking: Bool, in target: IMKTextInput) -> Bool {
        let isHistoryRow = clipboardWasShown && !session.clipboardShown
        guard undoesTypedTextByWord(target), text.utf16.count > 1, isHistoryRow || text.contains(where: \.isWhitespace) else { return false }
        commitRow()
        markRow(" ", replacing: nil, in: target, for: "text put in a code editor as one change", thenPutting: text)
        if !marking { commitRow() }
        return true
    }

    static func moveCaret(_ outputs: [SessionOutput]) -> Bool {
        outputs.contains { if case .moveCaret = $0 { true } else { false } }
    }

    @MainActor
    private func miscountsLineBreaks(_ target: IMKTextInput) -> Bool {
        let app = target.bundleIdentifier()
        return chromiumApp(app) && !CodeEditors.contains(app) && !Self.isTerminal(target) && !FieldInfo(app: app).tellsNoField
    }
}
