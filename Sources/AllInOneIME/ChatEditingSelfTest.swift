import AllInOneIMECore
import AppKit

extension SelfTest {
    static func shiftEnter(_ c: AllInOneIMEInputController, _ client: FakeTextClient) -> Bool {
        press(c, client, "\r", code: VirtualKey.returnKey, flags: .shift)
    }

    static func testConversation(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        testQuestionChat(controller, client, snapshotDirectory: snapshotDirectory)
        testChatEditing(controller, client, snapshotDirectory: snapshotDirectory)
    }

    static func testChatEditing(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        section(
            "the conversation: text selected with the mouse, its line a text field (canned answers)",
            needs: drawsOffscreen ? [] : .composing)
        var copied: [String] = []
        let saved = (
            converter: controller.services.converter, settings: settings, load: controller.services.loadSettings,
            copy: controller.copyText, clipboard: controller.readClipboard, secure: controller.services.secureInputActive
        )
        defer {
            controller.commitComposition(client)
            (controller.services.converter, settings, controller.services.loadSettings) = (saved.converter, saved.settings, saved.load)
            (controller.copyText, controller.readClipboard, controller.services.secureInputActive) = (
                saved.copy, saved.clipboard, saved.secure
            )
            controller.applySettings()
        }
        settings.provider = .apple
        settings.uiLanguage = "zh"
        (settings.typeOut, settings.rememberQuestions) = (false, false)
        let fixed = settings
        controller.services.converter = Converter(loadConfig: { fixed }, appleModel: CannedChatModel(answers: ChatEditingText.answers))
        controller.services.loadSettings = { fixed }
        controller.services.secureInputActive = { false }
        controller.copyText = { copied.append($0) }
        controller.applySettings()
        controller.composer.setInputMode(.english)
        chatAnswerSelected(controller, client, copied: { copied }, snapshotDirectory: snapshotDirectory)
        chatLineEdited(controller, client, copied: { copied }, snapshotDirectory: snapshotDirectory)
    }

    enum ChatEditingText {
        static let question = "macOS 上怎么看某个端口被谁占用？"
        static let command = "lsof -nP -iTCP:8080 -sTCP:LISTEN"
        static let answer = "在终端里运行 \(command)，输出里的 COMMAND 和 PID 就是占用它的程序。要结束它，用 kill 加 PID。"
        static let improve = "明天会议我来不了了，帮我跟大家说一下"
        static let versions = ["明天的会议我没法参加了，麻烦帮我跟大家说一声。", "抱歉，我明天无法出席会议，烦请代为转告各位。"]
        static let next = "发给老板的，再客气一点"
        static let answers = [
            question: answer,
            improve: "```drafts\n" + zip(["自然", "正式"], versions).map { "label: \($0)\n\($1)" }.joined(separator: "\n---\n") + "\n```",
        ]
    }

    private static func chatAnswerSelected(
        _ controller: AllInOneIMEInputController, _ client: FakeTextClient,
        copied: () -> [String], snapshotDirectory: URL
    ) {
        guard startChat("question", ChatEditingText.question, controller, client) else { return }
        let view = CandidatePanel.shared.view, answer = ChatEditingText.answer, command = ChatEditingText.command
        let inserted = client.inserted.count
        guard let row = view.model.rows.firstIndex(where: { $0.said == answer }),
            let start = answer.range(of: command).map({ answer.distance(from: answer.startIndex, to: $0.lowerBound) })
        else {
            return check(false, "the answer's row is on the panel")
        }
        check(
            dragChat(view, row: row, from: start, to: start + command.count),
            "a drag over part of the answer: the points of its first and last character")
        check(
            controller.composer.chatSelection == command && view.model.chat?.selection?.text == command
                && controller.composer.isQuestionChat && client.inserted.count == inserted,
            "a drag selects the part dragged over, picks nothing (\(controller.composer.chatSelection ?? "-"))")
        _ = press(controller, client, "c", code: 0x08, flags: .command)
        check(
            copied().last == command && controller.composer.isQuestionChat && CandidatePanel.shared.isShowing
                && controller.panelModel().detail == "已复制" && controller.composer.chatSelection == command,
            "⌘C copies exactly the part selected, says 已复制, the panel and the selection stay (\(copied().last ?? "-"))")
        CandidatePanel.shared.show(controller.panelModel(), anchor: client.caretRect)
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            snapshot("chat-select-answer-\(suffix)", in: snapshotDirectory, appearance: appearance)
        }
        if let from = view.chatPoint(row: row, offset: start) {
            dragChat(view, from: from, to: NSPoint(x: from.x, y: view.bounds.maxY + 40))
        }
        let rest = String(answer.dropFirst(start))
        check(controller.composer.chatSelection == rest, "dragged past the message: selected up to its end")
        _ = escape(controller, client)
        check(controller.composer.chatSelection == nil && controller.composer.isQuestionChat, "Esc only takes the selection away")
        _ = escape(controller, client)
        check(!controller.composer.isComposing && client.inserted.count == inserted, "the next Esc closes, nothing inserted")
    }

    private static func chatLineEdited(
        _ controller: AllInOneIMEInputController, _ client: FakeTextClient,
        copied: () -> [String], snapshotDirectory: URL
    ) {
        guard startChat("improve", ChatEditingText.improve, controller, client) else { return }
        let composer = controller.composer, next = ChatEditingText.next
        controller.readClipboard = { .text(next) }
        _ = press(controller, client, "v", code: 0x09, flags: .command)
        _ = pump(timeout: 2) { composer.refineText == next }
        for _ in 0..<5 { _ = press(controller, client, "", code: VirtualKey.left, flags: .shift) }
        let input = controller.panelModel().input
        check(
            composer.refineText == next && composer.refineSelection == 6..<11 && input?.selection == 6..<11 && input?.caret == 6,
            "⌘V puts the clipboard on the line; ⇧← ×5 selects 再客气一点 (\(composer.refineSelection.map { "\($0)" } ?? "-"))")
        _ = pump(timeout: 8) { controller.panelModel().detail != "已复制" }
        CandidatePanel.shared.hide()
        CandidatePanel.shared.show(controller.panelModel(), anchor: client.caretRect)
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            snapshot("chat-line-selection-\(suffix)", in: snapshotDirectory, appearance: appearance)
        }
        _ = press(controller, client, "x", code: 0x07, flags: .command)
        check(copied().last == "再客气一点" && composer.refineText == "发给老板的，", "⌘X cuts the selection (\(composer.refineText))")
        _ = press(controller, client, "z", code: 0x06, flags: .command)
        check(composer.refineText == next && composer.refineSelection == 6..<11, "⌘Z brings it back, selected")
        let view = CandidatePanel.shared.view, inserted = client.inserted.count
        guard let first = view.model.rows.firstIndex(where: { $0.said == ChatEditingText.versions[0] }),
            let second = view.model.rows.firstIndex(where: { $0.said == ChatEditingText.versions[1] })
        else {
            return check(false, "@improve's versions are on the panel")
        }
        let part = String(Array(ChatEditingText.versions[0])[2..<6])
        check(
            dragChat(view, row: first, from: 2, to: 6) && composer.chatSelection == part
                && composer.refineSelection == nil && composer.isQuestionChat && client.inserted.count == inserted,
            "a drag over a version selects (the line's selection goes) and picks nothing (\(composer.chatSelection ?? "-"))")
        guard let point = view.chatPoint(row: second, offset: 3) else { return check(false, "a point on version 2") }
        mouse(view, .leftMouseDown, at: point)
        mouse(view, .leftMouseUp, at: point)
        check(
            client.inserted.last == ChatEditingText.versions[1] && !composer.isComposing,
            "a plain click on a version picks it (\(client.inserted.last ?? "-"))")
    }

    private static func startChat(
        _ name: String, _ text: String, _ controller: AllInOneIMEInputController,
        _ client: FakeTextClient
    ) -> Bool {
        controller.readClipboard = { .text(text) }
        _ = press(controller, client, "@", code: 0x13, flags: .shift)
        type(name, controller, client)
        _ = press(controller, client, "\t", code: VirtualKey.tab)
        _ = press(controller, client, "v", code: 0x09, flags: .command)
        _ = pump(timeout: 2) { controller.composer.sentText == text }
        _ = enter(controller, client)
        guard finishConversion(controller, "@\(name), round 1") else { return false }
        CandidatePanel.shared.hide()
        CandidatePanel.shared.show(controller.panelModel(), anchor: client.caretRect)
        return controller.composer.isQuestionChat
    }

    @discardableResult
    private static func dragChat(_ view: CandidateView, row: Int, from: Int, to: Int) -> Bool {
        guard let start = view.chatPoint(row: row, offset: from), let end = view.chatPoint(row: row, offset: to, end: true) else {
            return false
        }
        dragChat(view, from: start, to: end)
        return true
    }

    private static func dragChat(_ view: CandidateView, from: NSPoint, to: NSPoint) {
        mouse(view, .leftMouseDown, at: from)
        for step in 1...4 {
            let t = CGFloat(step) / 4
            mouse(view, .leftMouseDragged, at: NSPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
        }
        mouse(view, .leftMouseUp, at: to)
    }

    private static func mouse(_ view: CandidateView, _ type: NSEvent.EventType, at point: NSPoint) {
        guard let window = view.window,
            let event = NSEvent.mouseEvent(
                with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)
        else { return }
        switch type {
        case .leftMouseDown: view.mouseDown(with: event)
        case .leftMouseDragged: view.mouseDragged(with: event)
        default: view.mouseUp(with: event)
        }
    }
}

extension CandidateView {
    func chatPoint(row index: Int, offset: Int, end: Bool = false) -> NSPoint? {
        guard model.rows.indices.contains(index), rowLayouts.indices.contains(index) else { return nil }
        let said = model.rows[index].said
        let character = end ? offset - 1 : offset
        guard character >= 0, let range = Self.utf16Range(character..<character + 1, in: said) else { return nil }
        let drawn = chatDrawn(model.rows[index], index: index, layout: rowLayouts[index])
        return Self.laidOut(drawn.text, width: drawn.frame.width) { layout, container in
            let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let box = layout.boundingRect(forGlyphRange: glyphs, in: container)
            return NSPoint(x: drawn.frame.minX + (end ? box.maxX - 1 : box.minX + 1), y: drawn.frame.minY + box.midY)
        }
    }
}
