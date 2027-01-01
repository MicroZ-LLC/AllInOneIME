import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func typeOut(_ text: String, into client: IMKTextInput, after: NSRange? = nil) {
        stopTyping(insertingRest: true, waiting: false)
        let field = TypingField(client, pastesControls: Composer.actsInTerminal(text) && Self.isTerminal(client) && canPasteInTerminal())
        field.firstRange = after
        typingField = field
        typingPastes = field.pastesControls
        let caret = field.caret
        let app = client.bundleIdentifier() ?? ""
        let mistakes = session.typeOutMistakes && !Self.isTerminal(client) && !LearnedShared.store.typosOff(in: app) && caret != nil
        let layout = appliedLayout.flatMap(KeyboardLayout.cached(id:)) ?? KeyboardLayout.current()
        let keyboard = layout.map(TypeOut.Keyboard.init(layout:)) ?? .qwerty
        let random = typeOutRandom ?? { Double.random(in: 0..<1) }
        typist = TypeOut.Typist(TypeOut.plan(for: text, rate: session.typeOutRate, varies: session.typeOutVaries, mistakes: mistakes,
                                             keyboard: keyboard, random: random), start: caret ?? 0, length: field.length)
        let sleep = typeOutSleep
        log.notice("typing out \(text.count) characters (\(self.typist.typing.runs.filter(\.isSlip).count) typos to fix)")
        typingTask = Task { @MainActor [weak self] in
            var waited = false
            while true {
                if !waited, let delay = self?.typist.nextDelay { await sleep(delay) }
                guard let self, !Task.isCancelled, let field = self.typingField else { return }
                if self.services.secureInputActive() {
                    self.stopTyping(insertingRest: false, waiting: false)
                    return
                }
                let progress = self.typist.step(in: field)
                self.rememberFailure(app)
                if progress == .done { break }
                waited = progress == .waiting
                if waited { await sleep(0.05) }
                while !field.toPaste.isEmpty {
                    let control = field.toPaste.removeFirst()
                    let pasted = await self.pasteInTerminal(control)
                    guard !Task.isCancelled else { return }
                    guard let pasted else {
                        self.stopTyping(insertingRest: false)
                        return
                    }
                    if !pasted { field.type(" ") }
                }
            }
            guard let self, !Task.isCancelled else { return }
            let typedInto = self.typingField?.client
            self.typingTask = nil
            self.typingField = nil
            if let back = self.caretAfterTyping {
                self.caretAfterTyping = nil
                self.moveCaret(back: back, after: text, in: typedInto)
            }
        }
    }

    private static let comparedAfterClick = 200

    @MainActor
    func insertRest(_ rest: String, in field: TypingField) {
        guard field.clicked else { return insert(rest, into: field.client, replacing: field.firstRange ?? Self.notFound) }
        let typed = typist.typing.text(from: max(0, typist.typing.length - Self.comparedAfterClick))
        let end = typist.start + typist.typing.length
        guard !typed.isEmpty, keysWhileStopping.isEmpty else { return }
        let there = NSRange(location: end - typed.utf16.count, length: typed.utf16.count)
        let (sleep, session) = (typeOutSleep, fieldSession)
        pendingReplace = Task { @MainActor [weak self] in
            await sleep(Self.clickSettles)
            guard let self, !Task.isCancelled else { return }
            self.endReplace(inserted: false)
            guard self.fieldSession == session, !self.services.secureInputActive(), field.read(there) == typed else {
                log.notice("typing out: the rest dropped (after the click the field isn't known to be the same)")
                return
            }
            self.insert(rest, into: field.client, replacing: NSRange(location: end, length: 0))
        }
    }

    @MainActor
    func moveCaret(back: Int, after inserted: String?, in client: IMKTextInput?) {
        guard back > 0, let inserted, let client, !Self.isTerminal(client) else { return }
        let caret = client.selectedRange()
        let length = inserted.utf16.count
        guard caret.location != NSNotFound, caret.length == 0, back <= length, caret.location >= length else { return }
        let checked = min(length, 200)
        let expected = String(decoding: inserted.utf16.suffix(checked), as: UTF16.self)
        guard client.attributedSubstring(from: NSRange(location: caret.location - checked, length: checked))?.string == expected else {
            log.notice("caret not moved: the field doesn't have the snippet before its caret")
            return
        }
        let target = caret.location - back
        client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: NSRange(location: target, length: 0))
        if client.selectedRange().location != target { log.notice("caret not moved: the field didn't take it; it stays at the end") }
    }

    @MainActor
    func rememberFailure(_ app: String) {
        guard typist.fieldFailed, LearnedShared.store.turnTyposOff(in: app) else { return }
        log.error("typing out: \(app, privacy: .public) didn't take a typo's fix (\(self.typist.failure ?? "", privacy: .public)); no typos there again")
    }

    @MainActor
    func settleStop(in field: TypingField, insertingRest: Bool) {
        stopsInsertingRest = insertingRest
        let sleep = typeOutSleep
        typingTask = Task { @MainActor [weak self] in
            await sleep(0.02)
            guard let self, !Task.isCancelled, self.typingField === field else { return }
            self.stopTyping(insertingRest: insertingRest)
        }
    }

    @MainActor
    func keyWhileTypingOut(_ event: NSEvent, client: IMKTextInput?) -> Bool? {
        let typesText = Self.typesText(event)
        if stopsInsertingRest != nil {
            guard typesText else {
                stopTyping(insertingRest: true, waiting: false)
                return nil
            }
            keysWhileStopping.append((event, client))
            return true
        }
        if event.keyCode == VirtualKey.escape {
            stopTyping(insertingRest: false)
            return true
        }
        let pastesRest = typingPastes && Composer.actsInTerminal(typist.rest)
        guard stopTyping(insertingRest: true, waiting: typesText) else {
            keysWhileStopping.append((event, client))
            return true
        }
        return pastesRest ? true : nil
    }

    @MainActor
    func typeHeldKeys() {
        let held = keysWhileStopping
        keysWhileStopping = []
        guard !held.isEmpty else { return }
        let wasAtTap = atTap
        atTap = true
        defer { atTap = wasAtTap }
        for (event, client) in held where !handleNewKeyDown(event, client: client) {
            (client ?? clientOverride ?? self.client())?.insertText(event.characters ?? "", replacementRange: Self.notFound)
        }
    }

    @MainActor
    func typeLate(_ event: CGEvent, askedAt: TimeInterval) {
        let waited = ProcessInfo.processInfo.systemUptime - askedAt
        guard let client = client(), let key = NSEvent(cgEvent: event), Self.typesText(key), !RecentInput.shared.used([.press], within: waited) else { return }
        commitRow()
        guard !answeredOnce(key, { handleNewKeyDown(key, client: client) }) else { return }
        client.insertText(key.characters ?? "", replacementRange: Self.notFound)
    }

    static func typesText(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.isDisjoint(with: [.command, .control]), let characters = event.characters, !characters.isEmpty else {
            return false
        }
        return characters.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) && !(0xF700...0xF8FF).contains($0.value) }
    }
}
