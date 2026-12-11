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
    /// answer is the next question, ⏎ asks it as user and assistant turns, the panel grows into 问/答 rows with the next
    /// question's line on top and its round, every answer can be picked (↑, ⌘C), Esc goes back a round, the third
    /// round (`questionRounds` 3 here) offers where to go on (⌥1 the agent `@agent` hands to, then the other agents
    /// "installed", the web and copying; nothing is started or opened here), a long conversation is shortened for a small
    /// context and the panel scrolls within half the screen, and the thread is kept whole. Images: question-chat*.png,
    /// question-chat-handoff*.png.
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
        settings.questionRounds = 3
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
        check(panel.transcript && panel.rows.map(\.text) == ["问：what is rust", "答：" + answers["what is rust"]!]
              && panel.rows.map(\.label) == ["", "1"] && panel.highlighted == nil,
              "round 1: the question and its answer, numbered, no row highlighted: the next question's line is (\(panel.rows.map(\.text)))")
        check(panel.inputText == "追问 2/3 › ▏" && panel.footer == "⏎ 发送 · ⇧⏎ 上屏 · 1–3 选 · Esc 关闭",
              "the next question's line on top, with its round; the footer's keys (\(panel.inputText ?? "-") | \(panel.footer))")

        type("who made", controller, client)
        check(controller.panelModel().inputText == "追问 2/3 › who made▏" && controller.composer.phase == .choosing,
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
        panel = controller.panelModel()
        check(panel.rows.count == 4 && panel.rows[0].kind == .original && panel.rows[1].kind == .original
              && panel.rows[3].kind == .translation && panel.highlighted == nil && panel.rows[0].pickable == false,
              "the earlier round dimmed, the latest answer below it, no row highlighted; questions aren't picked")
        readmeSnapshot("question-chat", controller, client, in: snapshotDirectory)

        // ↑ moves onto the latest answer, ↑ again the earlier one; ⌘C copies it.
        for _ in 0..<2 { _ = press(controller, client, "", code: VirtualKey.up) }
        _ = command("c", code: 0x08)
        check(controller.composer.highlighted == 0 && copied.last == answers["what is rust"], "↑↑ selects round 1's answer, ⌘C copies it")
        _ = press(controller, client, "", code: VirtualKey.down)

        // ⌘⏎ shows where it can go on, before the last round; ⌫ hides it (Esc closes the chat, #132).
        _ = command("\r", code: VirtualKey.returnKey)
        check(controller.composer.showsHandoff && (controller.panelModel().handoff?.choices.isEmpty == false), "⌘⏎ shows where to go on")
        _ = press(controller, client, "", code: VirtualKey.delete)
        check(!controller.composer.showsHandoff && controller.composer.chatRound == 2, "⌫ hides it again")

        // Round 3, the last here: the hand-off row in place of the next question.
        guard followUp("why is it safe") else { return }
        panel = controller.panelModel()
        let choices = controller.composer.handoffChoices
        check(controller.composer.showsHandoff && (panel.inputText ?? "").hasPrefix("已经聊了 3 轮：在 Claude 或别的 AI 里接着聊\n1 Claude Code")
              && panel.footer.hasPrefix("⌥+数字 接着聊"),
              "after round 3: where to go on (\(panel.inputText?.replacingOccurrences(of: "\n", with: " / ") ?? "-") | \(panel.footer))")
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
        check(controller.composer.showsSavedAnswer && controller.composer.chatRounds.count == 3 && controller.composer.showsHandoff,
              "the saved thread shows its 3 rounds and where to go on")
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
        settings.questionRounds = 5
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
}
