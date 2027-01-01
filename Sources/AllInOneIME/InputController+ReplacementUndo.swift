import AllInOneIMECore
import AppKit
import InputMethodKit

struct ReplacedText {
    let undo: ReplacementUndo
    let fieldSession: Int
}

extension AllInOneIMEInputController {
    private static let undoLooks: [Duration] = [.milliseconds(10), .milliseconds(20), .milliseconds(30), .milliseconds(60), .milliseconds(120),
                                                .milliseconds(200)]

    @MainActor
    func replaceToken(_ text: String, range: Range<Int>, check: ReplacementCheck, marking: Bool, in target: IMKTextInput) {
        let what = "a row put in by a key"
        let replaced = check.apply(text, range: range, read: Self.reader(of: target),
                                   replace: { text, range in
                                       let range = NSRange(location: range.lowerBound, length: range.count)
                                       if marking { markRow(text, replacing: range, in: target, for: what) } else { target.insertText(text, replacementRange: range) }
                                   },
                                   insert: { text in
                                       if marking, text.utf16.count < 2 { markRow(text, replacing: nil, in: target, for: what) } else { insert(text, into: target) }
                                   })
        if replaced {
            replacedText = ReplacedText(undo: ReplacementUndo(original: check.expected, put: text, start: range.lowerBound), fieldSession: fieldSession)
            return
        }
        if marking, check.otherwise.isEmpty { markBeforeCaret(in: target, for: what + ", adding nothing") }
        let instead = check.otherwise.isEmpty ? "nothing" : "its plain insertion"
        log.notice("a row didn't take the token's place: other text in its range now (\(range.count, privacy: .public) UTF-16 units); \(instead, privacy: .public) put in instead")
    }

    @MainActor
    func followUndo(by key: KeyEvent, in target: IMKTextInput?) {
        guard InputSession.isUndo(key), let target, let replacedText, replacedText.fieldSession == fieldSession, !hasMarkedText,
              replacedText.undo.isStillPut(read: Self.reader(of: target)) else { return }
        let (session, pressed, undo) = (fieldSession, anchorToken, replacedText.undo)
        Task { @MainActor [weak self] in
            for look in Self.undoLooks {
                try? await Task.sleep(for: look)
                guard let self, self.fieldSession == session, self.anchorToken == pressed, !self.hasMarkedText else { return }
                let selected = Self.range(target.selectedRange())
                guard let caret = undo.caret(selected: selected, read: Self.reader(of: target)) else { continue }
                target.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: NSRange(location: caret, length: 0))
                let isThere = target.selectedRange() == NSRange(location: caret, length: 0)
                log.notice("⌘Z took a replacement back: the caret put after it (\(isThere ? "there" : "not seen there yet", privacy: .public))")
            }
        }
    }

    @MainActor
    private static func reader(of target: IMKTextInput) -> (Range<Int>) -> String? {
        { target.attributedSubstring(from: NSRange(location: $0.lowerBound, length: $0.count))?.string }
    }
}
