import AllInOneIMECore
import AppKit

/// Canned answers for the @question conversation's self-test, behind the on-device model's interface: nothing is sent
/// anywhere, and a small context makes a long conversation shortened (`QuestionChat.fit`).
final class CannedChatModel: AppleModelBackend, @unchecked Sendable {
    let contextSize: Int
    let answers: [String: String]
    private let lock = NSLock()
    private var _requests: [AppleModelRequest] = []
    var requests: [AppleModelRequest] { lock.withLock { _requests } }

    init(contextSize: Int = 4096, answers: [String: String]) {
        self.contextSize = contextSize
        self.answers = answers
    }

    var availability: AppleModelAvailability { .available }
    var supportedLanguages: Set<String> { ["en", "zh"] }

    func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
        lock.withLock { _requests.append(request) }
        let text = answers[request.prompt] ?? "An answer to: \(request.prompt)"
        return AsyncThrowingStream { continuation in
            continuation.yield(AppleModelSnapshot(text: text))
            continuation.finish()
        }
    }
}

extension SelfTest {
    /// Settings → General → "Continue a conversation in", with an agent that isn't installed right now (Kiro CLI here) in
    /// the list: "@agent's agent" taken out is offered to add again (`missingContinueChoices`). (Which entries are chips,
    /// and where an edit puts them: QuestionChatTests.)
    static func testContinueListOffersAtAgentAgain(snapshotDirectory: URL) {
        section("Continue a conversation in: @agent's agent taken out is offered again")
        let url = snapshotDirectory.appendingPathComponent("continue-config.json")
        defer {
            try? FileManager.default.removeItem(at: url)
            AgentAvailability.forget()
        }
        for (program, installed) in [("claude", true), ("gemini", true), ("kiro-cli", false)] {
            AgentAvailability.pretend(program, installed: installed)
        }
        var config = Config.default
        config.agent = .claude
        config.questionContinueIn = [.atAgent, .kiroCLI, .geminiCLI, .claudeCode, .chatgpt, .copy]
        try? config.write(to: url)
        let model = SettingsModel(configURL: url)
        model.removeContinueIn(.atAgent)
        check(model.missingContinueChoices.first == .atAgent,
              "taken out, @agent's agent is offered to add again (\(model.missingContinueChoices.map(\.rawValue)))")
    }

    /// An @question conversation through the controller, with canned answers (`CannedChatModel`): typing after the
    /// answer is the next question, ⏎ asks it as user and assistant turns, the panel grows into a chat ("你" and "AI",
    /// each round's name, the header with the round, no maximum) with the next question's line at the bottom, sized to
    /// the current round with the earlier ones above it, every answer can be picked (↑, which brings it into view, ⌘C),
    /// ⌫ goes back a round, there is no last round: ⌘⏎ offers where to go on (⌥1 the agent `@agent` hands to, then the
    /// other agents "installed", the web and copying; nothing is started or opened here), a long conversation is
    /// shortened for a small context and the panel scrolls within half the screen, and the thread is kept whole. Images:
    /// question-chat*.png, question-chat-handoff*.png.
    static func testQuestionChat(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        section("@question: a conversation in the panel (canned answers)", needs: .composing)
        let answers = [
            "what is rust": "Rust is a systems programming language focused on safety, speed and concurrency.",
            "who made it": "Graydon Hoare started it in 2006; Mozilla sponsored it from 2009.",
            "why is it safe": "Its ownership rules and borrow checker catch memory errors when the code is compiled, not when it runs.",
        ]
        let model = CannedChatModel(answers: answers)
        var started: [String] = [], opened: [String] = [], copied: [String] = [], agentArguments: [[String]] = []
        let saved = (converter: controller.services.converter, settings: settings, open: controller.openItem, copy: controller.copyText,
                     agent: controller.services.continueInAgent, installed: controller.services.agentInstalled)
        defer {
            controller.commitComposition(client)
            (controller.services.converter, settings, controller.openItem, controller.copyText, controller.services.continueInAgent, controller.services.agentInstalled)
                = (saved.converter, saved.settings, saved.open, saved.copy, saved.agent, saved.installed)
            controller.applySettings()
            controller.composer.setInputMode(settings.defaultInput)
        }
        settings.provider = .apple
        settings.rememberQuestions = true
        let fixed = settings
        controller.services.converter = Converter(loadConfig: { fixed }, appleModel: model)
        controller.openItem = { opened.append($0) }
        controller.copyText = { copied.append($0) }
        controller.services.continueInAgent = { agentArguments.append($0); started.append($1) }
        // The agents "installed" here, whatever is on this Mac: Claude Code and Gemini CLI, and the custom one once set.
        controller.services.agentInstalled = { kind, custom in kind == .claude || kind == .gemini || (kind == .custom && !custom.isEmpty) }
        controller.applySettings()
        controller.composer.setInputMode(.english)
        QuestionHistoryStore.clear()
        func ask(_ question: String) {
            _ = press(controller, client, "@", code: 0x13, flags: .shift)
            type("question", controller, client)
            _ = press(controller, client, "\t", code: VirtualKey.tab)
            type(question, controller, client)
            _ = enter(controller, client)
        }
        func followUp(_ question: String) -> Bool {
            type(question, controller, client)
            _ = enter(controller, client)
            return finishConversion(controller, "follow-up: \(question)")
        }
        func command(_ characters: String, code: UInt16) -> Bool {
            press(controller, client, characters, code: code, flags: .command)
        }

        ask("what is rust")
        guard finishConversion(controller, "@question, round 1") else { return }
        var panel = controller.panelModel()
        checkChatRows(panel, round: 1, answer: answers["what is rust"] ?? "")

        type("who made", controller, client)
        check(controller.panelModel().inputText == "who made▏" && controller.composer.phase == .choosing,
              "typing goes into the next question (\(controller.panelModel().inputText ?? "-"))")
        type(" it", controller, client)
        _ = enter(controller, client)
        check(controller.composer.isQuestionChat && controller.composer.chatRound == 2, "⏎ asks it as round 2")
        guard finishConversion(controller, "@question, round 2") else { return }
        if let request = model.requests.last {
            check(request.examples.map(\.prompt) == ["what is rust"] && request.examples.map(\.response) == [answers["what is rust"]!]
                  && request.prompt == "who made it" && request.instructions == Prompt.commandRequest(.question, input: "", config: fixed).system.map(\.text).joined(separator: "\n\n"),
                  "round 2 is sent as turns: the first question and answer, then the new question, plainly")
        }
        checkChatRows(controller.panelModel(), round: 2, answer: "")
        readmeSnapshot("question-chat", controller, client, in: snapshotDirectory)
        testChatSizedToItsRound(controller, client)

        // ↑ moves onto the latest answer, ↑ again the earlier one, scrolled into view; ⌘C copies it.
        for _ in 0..<2 { _ = press(controller, client, "", code: VirtualKey.up) }
        _ = command("c", code: 0x08)
        check(controller.composer.highlighted == 0 && copied.last == answers["what is rust"], "↑↑ selects round 1's answer, ⌘C copies it")
        testChatHighlightInView(controller.panelModel(), anchor: client.caretRect)
        _ = press(controller, client, "", code: VirtualKey.down)
        _ = press(controller, client, "\u{1B}", code: VirtualKey.escape)
        check(controller.composer.isQuestionChat && controller.panelModel().highlighted == nil, "Esc on a row goes back to the line")

        // ⌘⏎ shows where it can go on; ⌫ hides it (Esc closes the chat, #132).
        _ = command("\r", code: VirtualKey.returnKey)
        check(controller.composer.showsHandoff && (controller.panelModel().handoff?.choices.isEmpty == false), "⌘⏎ shows where to go on")
        _ = press(controller, client, "", code: VirtualKey.delete)
        check(!controller.composer.showsHandoff && controller.composer.chatRound == 2, "⌫ hides it again")

        // Round 3: no last round (owner, 0.7.8); ⌘⏎ shows where it can go on.
        guard followUp("why is it safe") else { return }
        check(!controller.composer.showsHandoff && controller.panelModel().chat?.title == "Apple Intelligence · 第 3 轮"
              && controller.panelModel().inputText == "▏", "after round 3 the conversation goes on, no hand-off offered")
        _ = command("\r", code: VirtualKey.returnKey)
        panel = controller.panelModel()
        let choices = controller.composer.handoffChoices
        check(controller.composer.showsHandoff && (panel.inputText ?? "").hasPrefix("在 Claude 或别的 AI 里接着聊\n1 Claude Code")
              && panel.footer.hasPrefix("⌥+数字 接着聊"),
              "⌘⏎: where to go on (\(panel.inputText?.replacingOccurrences(of: "\n", with: " / ") ?? "-") | \(panel.footer))")
        check(choices == [.claudeCode, .geminiCLI, .claudeWeb, .chatgpt, .copy] && panel.handoff?.choices.map(\.name).prefix(2) == ["Claude Code", "Gemini CLI"]
              && panel.handoff?.choices.map(\.shortcut) == choices.indices.map { String($0 + 1) },  // numbers, ⌥ in the footer (0.7.5)
              "the agent @agent hands to first, then the other agents installed, then the web and Copy (\(choices.map(\.rawValue)))")
        _ = pump(timeout: 3) { controller.panelModel().detail == nil }  // the image without round 2's "copied"
        readmeSnapshot("question-chat-handoff", controller, client, in: snapshotDirectory)
        let kept = QuestionHistoryStore.history.entries.first
        check(kept?.thread.map(\.question) == ["what is rust", "who made it", "why is it safe"] && kept?.question == "what is rust",
              "the whole thread is kept under its first question (\(kept?.thread.count ?? 0) rounds)")

        // ⌥ and the copy choice's number: the conversation on the clipboard, in Markdown; nothing inserted.
        if let copy = choices.firstIndex(of: .copy) {
            let inserted = client.inserted.count
            _ = press(controller, client, "", code: keyCodes[Character(String(copy + 1))] ?? 0, flags: .option)  // ⌥digit since #99
            check(copied.last?.hasPrefix("**Q:** what is rust\n\n**A:** Rust is") == true && copied.last?.contains("**Q:** why is it safe") == true
                  && !controller.composer.isComposing && client.inserted.count == inserted,
                  "⌥\(copy + 1) copies the conversation in Markdown, nothing inserted")
        }

        // Picked again from the recent questions: the rounds, to go on with (or hand over).
        _ = press(controller, client, "@", code: 0x13, flags: .shift)
        type("question", controller, client)
        _ = press(controller, client, "\t", code: VirtualKey.tab)
        type("1", controller, client)
        check(controller.composer.showsSavedAnswer && controller.composer.chatRounds.count == 3 && !controller.composer.showsHandoff,
              "the saved thread shows its 3 rounds, to go on with")
        _ = command("\r", code: VirtualKey.returnKey)
        type("go deeper", controller, client)
        _ = press(controller, client, "¡", code: 0x12, flags: .option)  // ⌥1 (U.S. types ¡)
        check(started.count == 1 && started[0].hasPrefix("**Q:** what is rust") && started[0].hasSuffix("Let's continue this discussion.\n\ngo deeper"),
              "⌥1 hands it to Claude Code with the follow-up as its first message (nothing started here)")
        check(agentArguments == [["claude", "--"]], "…started as @agent starts it, `claude -- <conversation>` (\(agentArguments))")
        // Another agent picked for @agent (a custom one, `/bin/echo --`): it's ⌥1, by its name; the others follow, more
        // than 5 choices now, each started as @agent starts it.
        (settings.agent, settings.agentCommand) = (.custom, ["/bin/echo", "--"])
        controller.applySettings()
        controller.composer.setInputMode(.english)
        func recall() {
            _ = press(controller, client, "@", code: 0x13, flags: .shift)
            type("question", controller, client)
            _ = press(controller, client, "\t", code: VirtualKey.tab)
            type("1", controller, client)
            _ = command("\r", code: VirtualKey.returnKey)
        }
        recall()
        let six = controller.panelModel()
        _ = press(controller, client, "£", code: 0x14, flags: .option)  // ⌥3
        check(controller.composer.handoffChoices.count == 6 && six.handoff?.choices.map(\.name).prefix(2) == ["echo", "Claude Code"]
              && six.handoff?.choices.last?.name == "复制" && six.footer.hasPrefix("⌥+数字 接着聊") && agentArguments.last == ["gemini", "-i"],
              "another agent picked: ⌥1 is it, the others after it, ⌥3 starts Gemini CLI as `gemini -i` "
              + "(\(six.inputText?.replacingOccurrences(of: "\n", with: " / ") ?? "-") | \(six.footer) | \(agentArguments.last ?? []))")
        recall()
        _ = press(controller, client, "¡", code: 0x12, flags: .option)  // ⌥1 (U.S. types ¡)
        check(agentArguments.last == ["/bin/echo", "--"] && started.last?.hasSuffix("Let's continue this discussion.") == true,
              "…and ⌥1 gives the custom agent the conversation as its last argument (\(agentArguments.last ?? []))")
        // A configured list with "@agent's agent" follows the agent picked: the custom one here, in its place.
        settings.questionContinueIn = [.chatgpt, .atAgent, .copy]
        controller.applySettings()
        check(controller.composer.handoffChoices == [.chatgpt, .customAgent, .copy],
              "a list with @agent's agent offers the agent picked in its place (\(controller.composer.handoffChoices.map(\.rawValue)))")
        settings.questionContinueIn = nil
        (settings.agent, settings.agentCommand) = (.claude, [])
        controller.applySettings()
        controller.composer.setInputMode(.english)

        // ⌫ with nothing typed goes back a round (Esc closes the chat, #132); ⏎ with nothing typed keeps the conversation;
        // ⇧⏎ inserts the latest answer, dropping a half-typed question.
        ask("what is rust")
        guard finishConversion(controller, "@question, from the cache") else { return }
        guard followUp("who made it") else { return }
        _ = press(controller, client, "", code: VirtualKey.delete)
        check(controller.composer.isQuestionChat && controller.composer.chatRound == 1, "⌫ with nothing typed goes back a round")
        let before = client.inserted.count
        _ = enter(controller, client)
        check(client.inserted.count == before && controller.composer.isQuestionChat && controller.composer.chatRound == 1,
              "⏎ with nothing typed inserts nothing, the conversation stays")
        type("half typed", controller, client)
        _ = shiftEnter(controller, client)
        check(client.inserted.last == answers["what is rust"] && !controller.composer.isComposing, "⇧⏎ inserts the latest answer, the half-typed question dropped")

        // A long conversation for a small context: shortened, and said so; the panel scrolls within half the screen.
        let long = String(repeating: "This answer goes on and on to fill the model's small context. ", count: 30)
        let small = CannedChatModel(contextSize: 1800, answers: ["one": long, "two": long, "three": long])
        controller.services.converter = Converter(loadConfig: { fixed }, appleModel: small)
        controller.applySettings()
        ask("one")
        guard finishConversion(controller, "a long answer, round 1") else { return }
        guard followUp("two"), followUp("three") else { return }
        // (The hand-off's notice may still be up in its place for a moment.)
        _ = pump(timeout: 8) { (controller.panelModel().detail ?? "").contains("前面几轮已缩短") }
        check(controller.lastShortened && (controller.panelModel().detail ?? "").contains("前面几轮已缩短"),
              "earlier rounds shortened to fit, said in the footer (\(controller.panelModel().detail ?? "-"))")
        CandidatePanel.shared.show(controller.panelModel(), anchor: client.caretRect)
        let height = CandidatePanel.shared.frame.height
        let half = floor((CandidatePanel.screen(for: client.caretRect)?.visibleFrame.height ?? 900) / 2)
        check(height <= half + 1, "the panel grows up to half the screen, then scrolls (\(Int(height)) of \(Int(half)) points)")
        readmeSnapshot("question-chat-long", controller, client, in: snapshotDirectory)
        testChatScroll(controller.panelModel(), anchor: client.caretRect)
        controller.commitComposition(client)
    }

    /// The wheel scrolls a conversation taller than the panel: while it's scrolled up, an answer coming in leaves the
    /// rows where they are; scrolled back to the bottom, they follow the answer's end again.
    static func testChatScroll(_ model: PanelModel, anchor: NSRect) {
        let panel = CandidatePanel.shared
        var streaming = model
        func comeIn(_ text: String) {
            streaming.rows[streaming.rows.count - 1].text += text
            panel.show(streaming, anchor: anchor)
        }
        func wheel(_ points: Int32) {
            guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: points, wheel2: 0,
                                      wheel3: 0).flatMap(NSEvent.init(cgEvent:)) else { return }
            panel.view.scrollWheel(with: event)
        }
        defer { panel.hide() }
        let more = String(repeating: " More of the answer comes in, a line or two at a time.", count: 12)
        comeIn(more + more)  // taller than half of any screen
        let end = panel.view.rowsShift
        wheel(120)
        let up = panel.view.rowsShift
        comeIn(more)
        check(end > 0 && up < end && panel.view.rowsShift == up,
              "scrolled up, the conversation stays put while the answer comes in (\(Int(end)) → \(Int(up)) → \(Int(panel.view.rowsShift)))")
        wheel(-100_000)
        let bottom = panel.view.rowsShift
        comeIn(more)
        check(bottom > end && panel.view.rowsShift > bottom,
              "at the bottom, it follows the answer's end (\(Int(bottom)) → \(Int(panel.view.rowsShift)))")
    }

    /// The chat's rows after round 1 (`answer` its answer) or round 2: 你 and AI, each round's name over its question
    /// once there are two, the earlier dimmed, no row highlighted (the next question's line is, 接着问… while empty), ⇧⏎'s
    /// mark on the latest answer, the header with the round from round 2.
    static func checkChatRows(_ panel: PanelModel, round: Int, answer: String) {
        func pair(_ round: String?) -> [PanelModel.ChatLine?] {
            [.question(badge: "你", prefix: "问：", round: round), .answer(badge: "AI", prefix: "答：")]
        }
        guard round == 2 else {
            check(panel.transcript && panel.rows.map(\.said) == ["what is rust", answer] && panel.rows.map(\.chatLine) == pair(nil)
                  && panel.highlighted == nil && panel.chat?.title == "Apple Intelligence" && panel.chat?.inserts == 1,
                  "round 1: 你 and the question, AI and its answer, no row highlighted (the next question's line is), ⇧⏎'s mark "
                  + "on the answer (\(panel.rows.map(\.text)) | \(panel.chat?.title ?? "-"))")
            check(panel.inputText == "▏" && panel.chat?.placeholder == "接着问…" && panel.footer == "⏎ 追问 · ⇧⏎ 上屏 · 1 选 · Esc 关闭",
                  "the next question's line, 接着问… while empty; the footer's keys (\(panel.inputText ?? "-") | \(panel.footer))")
            return
        }
        check(panel.rows.map(\.chatLine) == pair("第 1 轮") + pair("第 2 轮") && panel.rows.count == 4
              && panel.rows[0].kind == .original && panel.rows[1].kind == .original && panel.rows[3].kind == .translation
              && panel.highlighted == nil && panel.rows[0].pickable == false && panel.chat?.current == 2 && panel.chat?.inserts == 3
              && panel.chat?.earlier == "↑ 第 1 轮" && panel.chat?.title == "Apple Intelligence · 第 2 轮",
              "round 2: the whole conversation, each round's name, the earlier one dimmed, no row highlighted; questions aren't picked")
    }

    /// Round 1's answer highlighted (↑↑ in round 2) is scrolled into view on the panel.
    static func testChatHighlightInView(_ model: PanelModel, anchor: NSRect) {
        let panel = CandidatePanel.shared
        panel.show(model, anchor: anchor)
        let view = panel.view, clip = view.rowsClip ?? view.bounds
        check(view.rowFrame(2).map { $0.midY >= clip.minY && $0.midY <= clip.maxY } == true,
              "round 1's answer highlighted is scrolled into view (shift \(Int(view.rowsShift)))")
    }

    /// A conversation drawn as a chat is as tall as its current round: the earlier one is above it, out of view (the
    /// rows moved up by it), the current round's start at the top of the rows; typing keeps it so.
    static func testChatSizedToItsRound(_ controller: AllInOneIMEInputController, _ client: FakeTextClient) {
        let panel = CandidatePanel.shared
        defer { panel.hide() }
        let model = controller.panelModel()
        panel.show(model, anchor: client.caretRect)
        let view = panel.view
        let current = model.chat.flatMap { view.rowFrame($0.current) }
        let peek = CandidateView.ChatMetrics.fadeHeight  // round 1's end shows through the fade above it
        let below = current.map { $0.minY - (view.rowsClip?.minY ?? -100) } ?? -100
        check(view.rowsShift > 0 && below > -0.5 && below < peek + 0.5,
              "the panel is sized to round 2, round 1 above it out of view (shift \(Int(view.rowsShift)), "
              + "round 2 at \(Int(current?.minY ?? -1)), rows from \(Int(view.rowsClip?.minY ?? -1)))")
    }
}
