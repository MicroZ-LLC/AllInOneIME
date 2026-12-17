import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for revision 10's R10.11 (2026-12-11): the hand-off (⌘⏎) of a conversation asked through the second
// row (revised 2026-12-15, owner) carries the question as the panel shows it, the answers and, before them, the window's text first sent, once, as "**Context (Notes: window text):**"; never a re-read, never more of the window. Written from the
// spec by a separate agent (AGENTS.md rule 11), with FrontContextAcceptanceTests' stand-ins (the on-device model answers
// "OK") and FrontContextAskRowsRig.swift's readings R1-R9. How the spec's words are read:
//  H1. "After an ask through the second row": text that points ("总结这个") after One @ and after `@question`, the
//      window read and named in the second row, ⏎ on it (first and highlighted); that request carried the window's text
//      (the premise). Then a next question ("总结下") asked in the conversation, so that there are two answers.
//  H2. "Every hand-off target of ⌘⏎": ⌘⏎ shows where the conversation can go on; each is picked by a click on it
//      (`SessionEvent.handoff`, its place among those shown): copying the conversation, Claude on the web, ChatGPT,
//      Gemini on the web, and a coding agent in Terminal (Claude Code and Gemini CLI, both set installed). The input
//      method's own session in Terminal is offered only where the questions went to it, not with the on-device model.
//  H3. "What a target gets": everything that left for it, read back: what was put on the clipboard, the text a web
//      address carries (its `q`), the first message a Terminal agent was started with.
//  H4. "The question as shown and the answers": both questions as typed and both answers are in it; "none of the
//      window's text": no word of the window's title or of any of its lines, anywhere in it.

@Suite(.serialized, FrontContextOn())
struct FrontContextAskRowsHandOffAcceptanceTests {
    typealias Rig = AskRowsRig
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Request = AskRowsRig.Request

    /// The answer the stand-in model gives.
    static let answer = "OK"
    static let commandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)

    /// The window in front: Notes, a title and three lines (named "Notes: window text, 4 lines", as `Suite.window`), every
    /// word of them its own.
    static let title = "Pellucid Larder"
    static let lines = ["Quinsy barrow \(Suite.marker)", "Vellum tarragon 0417", "Moss ferrule hatch"]
    static let window = FrontContext(app: "Notes", source: .window(title: title, lines: lines))
    static let windowWords = ([title] + lines).flatMap { $0.split(separator: " ").map(String.init) }

    struct Target: Sendable, CustomTestStringConvertible {
        var destination: ChatHandoff.Destination
        var name: String
        var testDescription: String { name }
    }

    static let targets = [
        Target(destination: .copy, name: "copy the conversation"),
        Target(destination: .claudeWeb, name: "Claude on the web"),
        Target(destination: .chatgpt, name: "ChatGPT"),
        Target(destination: .gemini, name: "Gemini on the web"),
        Target(destination: .claudeCode, name: "Claude Code in Terminal"),
        Target(destination: .geminiCLI, name: "Gemini CLI in Terminal"),
    ]

    // MARK: - The field

    /// A field whose window can be read, every target offered (the coding agents set installed); the first message of
    /// each agent started in Terminal kept.
    static func field() -> (Field, Locked<[String]>) {
        var config = Suite.config()
        config.questionContinueIn = targets.map(\.destination)
        let started = Locked<[String]>(initialState: [])
        let field = Field(Shell(window), config: config) { host in
            host.session.services.agentInstalled = { _, _ in true }
            host.session.services.continueInAgent = { _, prompt in started.withLock { $0.append(prompt) } }
        }
        return (field, started)
    }

    /// Whether the conversation is up with an answer in for each of `rounds` rounds.
    static func answered(_ field: Field, rounds: Int) -> Bool {
        let composer = field.host.composer
        return composer.isQuestionChat && composer.chatRounds.count == rounds
            && composer.chatRounds.allSatisfy { $0.answer.contains(answer) }
    }

    /// What left the field since `copied` copies and `opened` openings (H3): the clipboard's texts, the text each web
    /// address carries (the address itself where it carries none), the agents' first messages.
    static func handed(_ field: Field, _ started: Locked<[String]>, copied: Int, opened: Int) -> [String] {
        let links = field.host.opened.dropFirst(opened).map { link in
            URLComponents(string: link)?.queryItems?.first { $0.name == "q" }?.value ?? link
        }
        return Array(field.host.copied.dropFirst(copied)) + links + started.withLock { $0 }
    }

    // MARK: - R10.11

    /// "@总结这个" asked through the second row (the window's text went with it), then "总结下" asked in the conversation;
    /// ⌘⏎ and a target picked: it gets both questions, both answers and the first-sent window text once, in a Context block; the window is not read again.
    @Test(arguments: ["", "question"], targets)
    func r10_11_theHandOffCarriesTheQuestionsAnswersAndTheFirstSentWindowOnce(command: String, target: Target) async throws {
        let (field, started) = Self.field()
        Request(command, "总结这个", pinyin: "zongjiezhege").write(field)
        try #require(Rig.secondIndex(field) != nil, "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        try #require(await field.settle { Rig.secondIndex(field) == 0 && field.shell.reads == 1 && Rig.comment(field).contains(Rig.windowChip) },
                     "read \(field.shell.reads): \(Rig.shown(field))")
        try #require(Rig.highlighted(field) == Rig.second, "\(Rig.shown(field))")
        field.press(FakeHost.enter)
        try #require(await field.settle { Self.answered(field, rounds: 1) }, "no answer in: \(Rig.shown(field))")
        try #require(Rig.sentTheWindow(field), "the second row sent without the window: \(Rig.prompts(field))")
        field.write(pinyin: "zongjiexia")
        field.press(FakeHost.enter)
        try #require(await field.settle { Self.answered(field, rounds: 2) }, "the next question wasn't asked: \(Rig.prompts(field))")

        let (copied, opened) = (field.host.copied.count, field.host.opened.count)
        field.press(Self.commandReturn)
        try #require(field.host.composer.showsHandoff, "⌘⏎ showed nowhere to go on: \(Rig.shown(field))")
        let place = try #require(field.host.composer.handoffChoices.firstIndex(of: target.destination),
                                 "not offered: \(field.host.composer.handoffChoices)")
        field.host.send(.handoff(place + 1))
        #expect(await field.settle { !Self.handed(field, started, copied: copied, opened: opened).isEmpty }, "nothing handed over")
        let text = Self.handed(field, started, copied: copied, opened: opened).joined(separator: "\n")
        #expect(text.contains("总结这个") && text.contains("总结下"), "the questions aren't both there: \(text)")
        #expect(text.components(separatedBy: Self.answer).count - 1 >= 2, "the answers aren't both there: \(text)")
        #expect(text.contains("**Context (Notes: window text):**"), "no Context block: \(text)")
        let once = ([Self.title] + Self.lines).filter { text.components(separatedBy: $0).count - 1 != 1 }
        #expect(once.isEmpty, "not the window's title and each line exactly once: \(once); \(text)")
        #expect(!text.contains("front_window"), "more than the first-sent text: \(text)")
        #expect(field.shell.reads == 1, "the window was read again: \(field.shell.reads)")
    }
}
