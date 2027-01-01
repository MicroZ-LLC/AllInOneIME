import AllInOneIMECore
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    private static let undoLooks: [Duration] = [.milliseconds(10), .milliseconds(30), .milliseconds(60), .milliseconds(120), .milliseconds(200)]
    private static let (looksUntilUntold, looksUntilUntoldInElectron) = (2, 4)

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
            replacedText = ReplacementUndo(original: check.expected, put: text, start: range.lowerBound)
            return
        }
        if marking, check.otherwise.isEmpty { markBeforeCaret(in: target, for: what + ", adding nothing") }
        let instead = check.otherwise.isEmpty ? "nothing" : "its plain insertion"
        log.notice("a row didn't take the token's place: other text in its range now (\(range.count, privacy: .public) UTF-16 units); \(instead, privacy: .public) put in instead")
    }

    @MainActor
    func followUndo(by key: KeyEvent, in target: IMKTextInput?) {
        followingUndo?.cancel()
        followingUndo = nil
        guard let undo = replacedText else { return }
        replacedText = nil
        guard InputSession.isUndo(key), let target, !hasMarkedText, let app = target.bundleIdentifier(), chromiumApp(app), !Self.isTerminal(target) else { return }
        guard Self.seen(undo, in: target) == .asBefore else {
            log.notice("⌘Z after a replacement: the caret isn't behind it any more, left alone")
            return
        }
        let session = fieldSession, clicks = ClicksSeen()
        let stopWatching = Self.watchClicks { clicks.any = true }
        followingUndo = Task { @MainActor [weak self] in
            defer { stopWatching() }
            await self?.putCaretBehind(undo, app: app, in: target) { [weak self] in
                self.map { $0.fieldSession == session && !$0.hasMarkedText && !$0.composer.isComposing } == true && !clicks.any && !Task.isCancelled
            }
        }
    }

    @MainActor
    private func putCaretBehind(_ undo: ReplacementUndo, app: String, in target: IMKTextInput, mayMove: @MainActor () -> Bool) async {
        var looksAsBefore = 0
        for look in Self.undoLooks {
            try? await Task.sleep(for: look)
            guard mayMove() else { return }
            let seen = Self.seen(undo, in: target)
            guard mayMove() else { return }
            looksAsBefore += seen == .asBefore ? 1 : 0
            let isUntold = looksAsBefore == (electronApp(app) ? Self.looksUntilUntoldInElectron : Self.looksUntilUntold)
            switch seen {
            case .selected, .asBefore where isUntold:
                Self.pressRight()
                log.notice("⌘Z took a replacement back: → pressed to put the caret after it (selection told: \(!isUntold, privacy: .public))")
                return
            case let .short(missing):
                await moveCaret(on: missing, app: app, mayMove: mayMove)
                return
            case .asBefore, .elsewhere: continue
            }
        }
        log.notice("⌘Z after a replacement: the caret left where it is")
    }

    @MainActor
    private func moveCaret(on missing: Int, app: String, mayMove: @MainActor () -> Bool) async {
        let access = LinesCaret.access, wakesTree = wakesTree(app)
        let found = await Task.detached(priority: .userInitiated) {
            access.focused(app, wakesTree).flatMap { field in access.caret(field).map { (field, $0) } }
        }.value
        guard mayMove(), let (field, caret) = found else { return }
        await Task.detached(priority: .userInitiated) { access.moveCaret(field, caret + missing) }.value
        log.notice("⌘Z took a replacement back: the caret moved on to its end")
    }

    @MainActor
    private static func seen(_ undo: ReplacementUndo, in target: IMKTextInput) -> ReplacementUndo.Seen {
        undo.seen(selected: range(target.selectedRange()), read: reader(of: target))
    }

    @MainActor
    private static func reader(of target: IMKTextInput) -> (Range<Int>) -> String? {
        { target.attributedSubstring(from: NSRange(location: $0.lowerBound, length: $0.count))?.string }
    }
}
