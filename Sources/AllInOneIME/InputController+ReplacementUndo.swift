import AllInOneIMECore
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    private static let undoLooks: [Duration] = [.milliseconds(10), .milliseconds(30), .milliseconds(60), .milliseconds(120), .milliseconds(200)]
    private static let (looksUntold, looksUntoldInElectron) = (2, 4)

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
        guard InputSession.isUndo(key), key.modifiers.contains(.command), let target, !hasMarkedText, let app = target.bundleIdentifier(),
              chromiumApp(app), !Self.isTerminal(target) else { return }
        let read = Self.reader(of: target)
        guard undo.isJustPut(selected: Self.range(target.selectedRange()), read: read) else {
            log.notice("⌘Z after a replacement: the caret isn't right behind it, left alone")
            return
        }
        let session = fieldSession, clicks = ClicksSeen(), isAtTheEnd = undo.isAtTheEnd(read: read)
        let stopWatching = Self.watchClicks { clicks.any = true }
        followingUndo = Task { @MainActor [weak self] in
            defer { stopWatching() }
            let ending = await self?.putCaretBehind(undo, isAtTheEnd: isAtTheEnd, app: app, in: target) { [weak self] in
                guard let self, self.fieldSession == session, !self.hasMarkedText, !self.composer.isComposing else { return false }
                return !clicks.any && !Task.isCancelled && self.keysReach(target)
            }
            if let ending { log.notice("⌘Z after a replacement: \(ending.rawValue, privacy: .public)") }
        }
    }

    @MainActor
    private func putCaretBehind(_ undo: ReplacementUndo, isAtTheEnd: Bool, app: String, in target: IMKTextInput,
                                mayMove: @MainActor () -> Bool) async -> UndoEnding {
        let wakesTree = wakesTree(app), looksNeeded = electronApp(app) ? Self.looksUntoldInElectron : Self.looksUntold
        var looksUntold = 0, last: ReplacementUndo.Seen?, lastCaret: Int?
        for look in Self.undoLooks {
            try? await Task.sleep(for: look)
            guard mayMove() else { return .left }
            let seen = Self.seen(undo, in: target), isSteady = seen == last
            (last, looksUntold) = (seen, looksUntold + (seen == .untold ? 1 : 0))
            if seen == .selected {
                collapse(undo, in: target)
                return .toldSelected
            }
            let shown = await Self.shown(undo, app: app, wakesTree: wakesTree)
            guard mayMove() else { return .left }
            switch (shown, seen) {
            case (.restoredSelected, _):
                collapse(undo, in: target)
                return .shownSelected
            case (.nothing, .untold) where (isAtTheEnd || UndoCaretTrial.chosen != .press) && looksUntold >= looksNeeded:
                collapse(undo, in: target)
                return .untoldAtTheEnd
            case let (.caret(field, caret), .short(missing)) where isSteady && caret == lastCaret && Self.seen(undo, in: target) == seen:
                let moveCaret = LinesCaret.access.moveCaret
                await Task.detached(priority: .userInitiated) { moveCaret(field, caret + missing) }.value
                return .movedOn
            case let (.caret(_, caret), .short) where isSteady: lastCaret = caret
            default: log.notice("⌘Z after a replacement: told \(String(describing: seen), privacy: .public), shown \(shown.name, privacy: .public)")
            }
        }
        return .notSeen
    }

    @MainActor
    private func collapse(_ undo: ReplacementUndo, in target: IMKTextInput) {
        let way = UndoCaretTrial.chosen, behind = NSRange(location: undo.start + undo.original.utf16.count, length: 0)
        switch way {
        case .press: Self.pressRight()
        case .mark: target.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: behind)
        case .insert: target.insertText("", replacementRange: behind)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            let told = target.selectedRange()
            log.notice("⌘Z after a replacement: \(way.rawValue, privacy: .public), \(behind.location, privacy: .public) asked, \(told.location, privacy: .public)+\(told.length, privacy: .public) told")
        }
    }

    @MainActor
    private static func shown(_ undo: ReplacementUndo, app: String, wakesTree: Bool) async -> UndoShown {
        let (result, lines) = (ResultCaret.access, LinesCaret.access)
        return await Task.detached(priority: .userInitiated) {
            guard let field = result.focused(app, wakesTree) else { return .nothing }
            if let selected = result.selected(field) { return selected.text == undo.original ? .restoredSelected : .otherSelected }
            return lines.caret(field).map { .caret(field, $0) } ?? .nothing
        }.value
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

private enum UndoCaretTrial: String {
    case press, mark, insert

    static var chosen: Self { UserDefaults.standard.string(forKey: "undoCaretTrial").flatMap(Self.init(rawValue:)) ?? .press }
}

private enum UndoEnding: String {
    case toldSelected = "what came back was told as selected, put behind it"
    case shownSelected = "what came back was seen selected with Accessibility, put behind it"
    case untoldAtTheEnd = "the app told nothing new and nothing follows, put behind it"
    case movedOn = "the caret was inside what came back, moved on to its end"
    case left = "a key, a click or another field came first, or Accessibility isn't allowed: the caret left alone"
    case notSeen = "nothing seen to put right, the caret left alone"
}

private enum UndoShown: Sendable {
    case restoredSelected, otherSelected, caret(FieldIdentity, Int), nothing

    var name: String {
        switch self {
        case .restoredSelected: "what came back selected"
        case .otherSelected: "another selection"
        case .caret: "a caret"
        case .nothing: "nothing"
        }
    }
}
