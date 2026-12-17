import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for where the conversation's "continue in" button goes after a provider's answer (the owner's decision
// of 2026-12-15): always a CLI session of the matching provider, never a website first. The input method's own session's
// answers go on in that session, as before; a provider's, by its model's maker: a Claude model to Claude Code, a GPT
// model to Codex CLI, a Gemini model to Gemini CLI, each in Terminal, interactive, with the whole conversation as its
// first message; without that CLI the maker's coding desktop app (found by bundle id), by its documented link; without
// either, the maker's web chat as ⌘⏎'s web entries; other models, ⌘⏎'s first as today. ⌘⏎'s list is unchanged. Written
// from the spec by a separate agent (AGENTS.md rule 11), with ContinueButtonAcceptanceTests' readings C1-C6. How the
// spec's words are read here:
//  M1. "The model's maker" is `ChatHandoff.maker(of:)` of the settings: the Claude API and AllInOneIME Cloud are Claude's;
//      Apple's on-device model is no maker's; Bedrock, the Gemini API and an OpenAI-compatible API by the model's name
//      (Bedrock's `modelId`, the others' model, their default where none is set), in any case: "claude" Anthropic's,
//      "gemini" Google's, GPT and OpenAI's o-models OpenAI's (OpenRouter's "maker/model" names too), anything else none.
//  M2. "That CLI is installed" is a program by its name ("claude", "codex", "gemini"); "the app" is found by its bundle id
//      (`ChatHandoff.claudeAppID`, `.codexAppID`), never by a name (`ChatHandoff.continueDestination`).
//  M3. A composer is set up as a field's session sets it up (`InputSession.applyChatSettings`, C3), its
//      `providerContinue` too: nil where the questions go to the input method's session, else the maker's destination.
//      Where it matters, ⌘⏎'s first is set to be somewhere else (another agent picked for @agent, or copying first), so
//      that going there isn't taken for going to the maker's.
//  M4. "As the ⌘⏎ agent entries start them": the same first message the list's Claude Code entry starts with
//      (`Composer.handOff(to:)`); Claude Code and Gemini CLI by the very effects their entries have. "Interactive, no
//      --model": what runs in Terminal is `claude --`, `codex --`, `gemini -i`, then the prompt; no "-p", "exec" or model.
//  M5. "The app gets the text in the link": `claude://code/new?q=<conversation>`, `codex://threads/new?prompt=<conversation>`
//      (the conversation as the web entries carry it), nothing on the clipboard; too long for a link
//      (`ChatHandoff.maxURLLength`, as the web entries): the link without it, the conversation on the clipboard, the
//      paste notice, as a web entry does then.
//  M6. "The label names the real target": "↗ Continue in Claude Code" ("↗ 在 Claude Code 中继续") for Claude Code and the
//      Claude app's Claude Code; "Codex" for Codex CLI and the Codex app; "Gemini CLI"; the web ones as ⌘⏎ names them
//      ("Claude", "ChatGPT", "Gemini"). The hint still names ⌘⏎.
//  M7. "In a field": `FakeHost` with the provider answering through a stubbed HTTP API (QHAcceptanceURLProtocol, no
//      network, an obviously fake key); the CLIs as `SessionServices.agentInstalled` finds programs, the apps as
//      `appInstalled`; what Terminal ran is `continueInAgent`'s arguments, a link is what the host opened.

struct ContinueByMakerAcceptanceTests {
    typealias Effect = Composer.Effect
    typealias Destination = ChatHandoff.Destination
    typealias Maker = ChatHandoff.Maker

    static let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    static let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    static let commandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)
    static let listKey = PlatformTerms.mac.command(PlatformTerms.mac.enter)
    static let words = ["alpha", "beta"]
    static let everyCLI: Set<String> = ["claude", "codex", "gemini"]
    static let bothApps: Set<String> = [ChatHandoff.claudeAppID, ChatHandoff.codexAppID]
    static let openRouter = "https://openrouter.ai/api/v1"
    /// What would pick a model or run the CLI once and quit, instead of its interactive session.
    static let notInteractive: Set<String> = ["--model", "-m", "-p", "--print", "exec", "e", "--prompt", "--yolo"]

    static func answer(_ word: String) -> String { "Answer \(word)." }

    // MARK: - The rig (M3)

    /// The settings a conversation's composer is set up from, and what is on this Mac.
    struct Setup: Sendable {
        var provider: Provider = .bedrock
        /// The provider's model (Bedrock's `modelId`); nil: its default.
        var model: String?
        var baseURL: String?
        /// The agent whose session answers the questions; nil: the provider does.
        var session: SessionAgent?
        var continueIn: [Destination]?
        /// The programs on this Mac, and the apps by bundle id.
        var programs: Set<String> = ["claude"]
        var apps: Set<String> = []
        var agent: AgentKind = .claude

        var config: Config {
            var config = Config.default
            config.provider = provider
            switch provider {
            case .bedrock: if let model { config.modelId = model }
            case .anthropic: config.anthropic = ProviderSettings(model: model, baseURL: baseURL)
            case .gemini: config.gemini = ProviderSettings(model: model, baseURL: baseURL)
            case .openai: config.openai = ProviderSettings(model: model, baseURL: baseURL)
            case .hosted, .apple: break
            }
            config.questionContinueIn = continueIn
            config.agent = agent
            return config
        }
    }

    static func composer(_ setup: Setup) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.remembersQuestions = false
        c.setInputMode(.english)
        let config = setup.config, programs = setup.programs, apps = setup.apps
        let installed: (AgentKind) -> Bool = { ChatHandoff.installed($0, in: config, program: programs.contains) }
        let choices = ChatHandoff.choices(config.questionContinueIn, picked: config.agent, installed: installed)
        c.questionSession = setup.session != nil
        c.questionSessionAgent = setup.session ?? .claude
        c.handoffChoices = setup.session.map { ChatHandoff.withSession(choices, agent: $0) } ?? choices
        c.pickedAgent = installed(config.agent) ? config.agent : nil
        c.providerContinue = c.questionSession ? nil : ChatHandoff.maker(of: config).map {
            ChatHandoff.continueDestination($0, program: programs.contains, app: apps.contains)
        }
        c.chatMessages = .english
        return c
    }

    @discardableResult
    static func type(_ text: String, _ c: Composer) -> [Effect] {
        text.flatMap { c.handleKeyDown($0 == " " ? spaceKey : k(String($0))).effects }
    }

    static func requestID(_ effects: [Effect]) -> Int? {
        for effect in effects {
            switch effect {
            case let .startCommand(_, _, id), let .startRefine(_, id): return id
            default: continue
            }
        }
        return nil
    }

    /// "@question alpha" ⏎, answered `answer` (or "Answer alpha."); then "beta" the same way, `rounds` rounds in all.
    static func conversation(_ setup: Setup, rounds: Int = 1, answer: String? = nil) throws -> Composer {
        let c = composer(setup)
        for (round, word) in words.prefix(rounds).enumerated() {
            if round == 0 {
                _ = c.handleKeyDown(at)
                type("question", c)
                _ = c.handleKeyDown(tab)
            }
            type(word, c)
            let id = try #require(requestID(c.handleKeyDown(enterKey).effects), "\(word) wasn't asked")
            _ = c.receive(ConversionResult(versions: [CandidateLine(answer ?? Self.answer(word), isComplete: true)]),
                          isFinal: true, id: id)
        }
        try #require(c.isQuestionChat && c.phase == .choosing && c.chatRound == rounds, "the premise: \(c.phase), round \(c.chatRound)")
        return c
    }

    static func panel(_ c: Composer, _ setup: Setup, _ language: String = "en") -> PanelModel {
        let config = setup.config
        return PanelPresenter(config: config, language: language, terms: .mac, agent: config.agent,
                              agentCommand: config.agentCommand).model(for: c)
    }

    /// The button says "↗ Continue in `name`" ("↗ 在 `name` 中继续"), VoiceOver without the arrow; its hint names ⌘⏎ (M6).
    static func expectButton(on c: Composer, _ setup: Setup, naming name: String, sourceLocation: SourceLocation = #_sourceLocation) {
        for language in ["en", "zh-Hans"] {
            let said = language == "en" ? "Continue in \(name)" : "在 \(name) 中继续"
            guard let button = panel(c, setup, language).chat?.continueButton else {
                Issue.record("no button (\(language))", sourceLocation: sourceLocation)
                continue
            }
            #expect(button.label == "↗ " + said, "\(language): \(button.label)", sourceLocation: sourceLocation)
            #expect(button.accessibilityLabel == said, "\(language): \(button.accessibilityLabel)", sourceLocation: sourceLocation)
            #expect(button.hint.contains(listKey), "\(language): \(button.hint)", sourceLocation: sourceLocation)
        }
    }

    // MARK: - What left

    /// A link without its query: "claude://code/new", "https://chatgpt.com/".
    static func base(_ url: URL) -> String {
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        return "\(parts?.scheme ?? "")://\(parts?.host ?? "")\(parts?.path ?? "")"
    }

    /// The conversation a link carries: its `q` (the web's, the Claude app's) or `prompt` (the Codex app's).
    static func linkText(_ url: URL, _ name: String? = nil) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
            .first { item in name.map { item.name == $0 } ?? (item.name == "q" || item.name == "prompt") }?.value
    }

    /// What `effects` hand the conversation over to, in order: "copy", "open <link>" (" with the text" when the link carries
    /// it), "Claude Code", "Codex", "agent <kind>", "session" (": <follow-up>").
    static func handedOver(_ effects: [Effect]) -> [String] {
        effects.compactMap { effect -> String? in
            switch effect {
            case .copy: return "copy"
            case let .openLink(url): return "open " + base(url) + (linkText(url) == nil ? "" : " with the text")
            case .continueInClaudeCode: return "Claude Code"
            case .continueInCodex: return "Codex"
            case let .continueInAgent(kind, _): return "agent \(kind.rawValue)"
            case let .continueClaudeSession(followUp): return followUp.isEmpty ? "session" : "session: \(followUp)"
            default: return nil
            }
        }
    }

    /// The first messages CLIs were started with.
    static func prompts(_ effects: [Effect]) -> [String] {
        effects.compactMap { effect -> String? in
            switch effect {
            case let .continueInClaudeCode(prompt), let .continueInAgent(_, prompt), let .continueInCodex(prompt): return prompt
            default: return nil
            }
        }
    }

    /// The text handed over: the clipboard's, a link's, a CLI's first message.
    static func handedText(_ effects: [Effect]) -> String {
        (effects.compactMap { effect -> String? in
            switch effect {
            case let .copy(text): return text
            case let .openLink(url): return linkText(url)
            default: return nil
            }
        } + prompts(effects)).joined(separator: "\n")
    }

    static func links(_ effects: [Effect]) -> [URL] {
        effects.compactMap { if case let .openLink(url) = $0 { url } else { nil } }
    }

    static func inserted(_ effects: [Effect]) -> [String] {
        effects.compactMap { effect -> String? in
            switch effect {
            case let .commit(text), let .commitAfterKey(text), let .typeOut(text), let .replaceSelection(text, _): return text
            default: return nil
            }
        }
    }

    // MARK: - The maker (M1)

    struct MakerCase: Sendable, CustomTestStringConvertible {
        var name: String
        var setup: Setup
        var maker: Maker?
        var testDescription: String { name }
    }

    static let makerCases = [
        MakerCase(name: "Claude API, its default model", setup: Setup(provider: .anthropic), maker: .anthropic),
        MakerCase(name: "Claude API, claude-opus-4-1", setup: Setup(provider: .anthropic, model: "claude-opus-4-1"), maker: .anthropic),
        MakerCase(name: "AllInOneIME Cloud", setup: Setup(provider: .hosted), maker: .anthropic),
        MakerCase(name: "Apple's on-device model", setup: Setup(provider: .apple), maker: nil),
        MakerCase(name: "Bedrock, the default Claude", setup: Setup(provider: .bedrock), maker: .anthropic),
        MakerCase(name: "Bedrock, anthropic.claude-3-5-sonnet",
                  setup: Setup(provider: .bedrock, model: "anthropic.claude-3-5-sonnet-20240620-v1:0"), maker: .anthropic),
        MakerCase(name: "Bedrock, openai.gpt-oss-120b", setup: Setup(provider: .bedrock, model: "openai.gpt-oss-120b-1:0"), maker: .openai),
        MakerCase(name: "Bedrock, Amazon Nova", setup: Setup(provider: .bedrock, model: "amazon.nova-pro-v1:0"), maker: nil),
        MakerCase(name: "Bedrock, DeepSeek R1", setup: Setup(provider: .bedrock, model: "us.deepseek.r1-v1:0"), maker: nil),
        MakerCase(name: "OpenAI, its default model", setup: Setup(provider: .openai), maker: .openai),
        MakerCase(name: "OpenAI, gpt-4o", setup: Setup(provider: .openai, model: "gpt-4o"), maker: .openai),
        MakerCase(name: "OpenAI, GPT-4.1 in capitals", setup: Setup(provider: .openai, model: "GPT-4.1"), maker: .openai),
        MakerCase(name: "OpenAI, o3", setup: Setup(provider: .openai, model: "o3"), maker: .openai),
        MakerCase(name: "OpenAI, o4-mini", setup: Setup(provider: .openai, model: "o4-mini"), maker: .openai),
        MakerCase(name: "OpenRouter, openai/gpt-5", setup: Setup(provider: .openai, model: "openai/gpt-5", baseURL: openRouter),
                  maker: .openai),
        MakerCase(name: "OpenRouter, anthropic/claude-sonnet-4.5",
                  setup: Setup(provider: .openai, model: "anthropic/claude-sonnet-4.5", baseURL: openRouter), maker: .anthropic),
        MakerCase(name: "a proxy's Claude-3.5-Sonnet in capitals",
                  setup: Setup(provider: .openai, model: "Claude-3.5-Sonnet", baseURL: openRouter), maker: .anthropic),
        MakerCase(name: "OpenRouter, google/gemini-2.5-pro",
                  setup: Setup(provider: .openai, model: "google/gemini-2.5-pro", baseURL: openRouter), maker: .google),
        MakerCase(name: "DeepSeek", setup: Setup(provider: .openai, model: "deepseek-chat", baseURL: "https://api.deepseek.com/v1"),
                  maker: nil),
        MakerCase(name: "Qwen", setup: Setup(provider: .openai, model: "qwen-max",
                                             baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1"), maker: nil),
        MakerCase(name: "Ollama's llama3.3", setup: Setup(provider: .openai, model: "llama3.3", baseURL: "http://localhost:11434/v1"),
                  maker: nil),
        MakerCase(name: "Gemini API, its default model", setup: Setup(provider: .gemini), maker: .google),
        MakerCase(name: "Gemini API, gemini-2.5-pro", setup: Setup(provider: .gemini, model: "gemini-2.5-pro"), maker: .google),
        MakerCase(name: "Gemini API, gemma-3-27b-it", setup: Setup(provider: .gemini, model: "gemma-3-27b-it"), maker: nil),
    ]

    @Test(arguments: makerCases)
    func maker_isTheMakerOfTheModelTheProviderAnswersWith(item: MakerCase) {
        let config = item.setup.config
        #expect(ChatHandoff.maker(of: config) == item.maker,
                "\(config.provider): \(config.settings(for: config.provider).model ?? "-") → \(String(describing: ChatHandoff.maker(of: config)))")
    }

    /// The premises of the defaults the cases above lean on.
    @Test func maker_theDefaultModelsAreWhatTheCasesSay() {
        #expect(Setup(provider: .openai).config.settings(for: .openai).model == "gpt-6-luna")
        #expect(Setup(provider: .gemini).config.settings(for: .gemini).model?.lowercased().contains("gemini") == true)
        #expect(Setup(provider: .bedrock).config.modelId.contains("anthropic.claude"))
    }

    // MARK: - Where it goes (M2)

    struct WhereCase: Sendable, CustomTestStringConvertible {
        var maker: Maker
        var programs: Set<String>
        var apps: Set<String>
        var destination: Destination
        var testDescription: String { "\(maker): CLIs \(programs.sorted()), apps \(apps.sorted()) → \(destination)" }
    }

    static let whereCases = [
        WhereCase(maker: .anthropic, programs: ["claude"], apps: [], destination: .claudeCode),
        WhereCase(maker: .anthropic, programs: Self.everyCLI, apps: Self.bothApps, destination: .claudeCode),
        WhereCase(maker: .anthropic, programs: ["codex", "gemini"], apps: [ChatHandoff.claudeAppID], destination: .claudeApp),
        WhereCase(maker: .anthropic, programs: ["codex", "gemini"], apps: [ChatHandoff.codexAppID], destination: .claudeWeb),
        WhereCase(maker: .anthropic, programs: [], apps: ["Claude", "Claude.app"], destination: .claudeWeb),
        WhereCase(maker: .anthropic, programs: [], apps: [], destination: .claudeWeb),
        WhereCase(maker: .openai, programs: ["codex"], apps: [], destination: .codexCLI),
        WhereCase(maker: .openai, programs: Self.everyCLI, apps: Self.bothApps, destination: .codexCLI),
        WhereCase(maker: .openai, programs: ["claude", "gemini"], apps: [ChatHandoff.codexAppID], destination: .codexApp),
        WhereCase(maker: .openai, programs: ["claude", "gemini"], apps: [ChatHandoff.claudeAppID], destination: .chatgpt),
        WhereCase(maker: .openai, programs: [], apps: ["ChatGPT", "ChatGPT.app", "Codex"], destination: .chatgpt),
        WhereCase(maker: .openai, programs: [], apps: [], destination: .chatgpt),
        WhereCase(maker: .google, programs: ["gemini"], apps: [], destination: .geminiCLI),
        WhereCase(maker: .google, programs: Self.everyCLI, apps: Self.bothApps, destination: .geminiCLI),
        WhereCase(maker: .google, programs: ["claude", "codex"], apps: Self.bothApps, destination: .gemini),
        WhereCase(maker: .google, programs: [], apps: [], destination: .gemini),
    ]

    /// Its CLI, else its coding app (by bundle id), else its web chat; never another maker's.
    @Test(arguments: whereCases)
    func where_theMakersCLIElseItsAppElseItsWebChat(item: WhereCase) {
        let found = ChatHandoff.continueDestination(item.maker, program: item.programs.contains, app: item.apps.contains)
        #expect(found == item.destination, "\(found)")
    }

    @Test func where_theAppsBundleIDs() {
        #expect(ChatHandoff.claudeAppID == "com.anthropic.claudefordesktop")
        #expect(ChatHandoff.codexAppID == "com.openai.codex")
    }

    // MARK: - The button after a provider's answer, its CLI here (M3, M4, M6)

    struct ButtonCase: Sendable, CustomTestStringConvertible {
        var name: String
        var setup: Setup
        var target: Destination
        var says: String
        /// What the click hands over (`handedOver`).
        var handed: String
        var testDescription: String { name }
    }

    static let buttonCases = [
        ButtonCase(name: "Claude API: Claude Code", setup: Setup(provider: .anthropic, programs: Self.everyCLI, agent: .gemini),
                   target: .claudeCode, says: "Claude Code", handed: "Claude Code"),
        ButtonCase(name: "Bedrock's Claude: Claude Code", setup: Setup(provider: .bedrock, programs: Self.everyCLI, agent: .gemini),
                   target: .claudeCode, says: "Claude Code", handed: "Claude Code"),
        ButtonCase(name: "AllInOneIME Cloud: Claude Code", setup: Setup(provider: .hosted, programs: Self.everyCLI, agent: .gemini),
                   target: .claudeCode, says: "Claude Code", handed: "Claude Code"),
        ButtonCase(name: "OpenAI's GPT: Codex", setup: Setup(provider: .openai, model: "gpt-5", programs: Self.everyCLI),
                   target: .codexCLI, says: "Codex", handed: "Codex"),
        ButtonCase(name: "OpenRouter's GPT: Codex",
                   setup: Setup(provider: .openai, model: "openai/gpt-5", baseURL: openRouter, programs: Self.everyCLI),
                   target: .codexCLI, says: "Codex", handed: "Codex"),
        ButtonCase(name: "Bedrock's gpt-oss: Codex", setup: Setup(provider: .bedrock, model: "openai.gpt-oss-120b-1:0", programs: Self.everyCLI),
                   target: .codexCLI, says: "Codex", handed: "Codex"),
        ButtonCase(name: "Gemini API: Gemini CLI", setup: Setup(provider: .gemini, programs: Self.everyCLI),
                   target: .geminiCLI, says: "Gemini CLI", handed: "agent gemini"),
        ButtonCase(name: "OpenRouter's Gemini: Gemini CLI",
                   setup: Setup(provider: .openai, model: "google/gemini-2.5-pro", baseURL: openRouter, programs: Self.everyCLI),
                   target: .geminiCLI, says: "Gemini CLI", handed: "agent gemini"),
    ]

    /// The maker's CLI, by its name, started as ⌘⏎'s agent entries start theirs, with the whole conversation; the panel
    /// closes and nothing goes into the field.
    @Test(arguments: buttonCases)
    func button_aProvidersAnswerGoesOnInItsMakersCLI(item: ButtonCase) throws {
        let button = try Self.conversation(item.setup), twin = try Self.conversation(item.setup)
        try #require(button.handoffShown.first != item.target, "the premise: ⌘⏎'s first is elsewhere: \(button.handoffShown)")
        #expect(button.continueTarget == item.target, "\(String(describing: button.continueTarget))")
        Self.expectButton(on: button, item.setup, naming: item.says)
        let codexNotice = button.messages.opened(named: "Codex")
        let clicked = button.handOff(digit: 0)
        #expect(Self.handedOver(clicked) == [item.handed], "\(clicked)")
        // The first message ⌘⏎'s Claude Code entry starts with; Claude Code and Gemini CLI by their entries' own effects.
        let entry = twin.handOff(to: item.target == .codexCLI ? .claudeCode : item.target)
        #expect(!Self.prompts(clicked).isEmpty && Self.prompts(clicked) == Self.prompts(entry), "\(clicked)\n⌘⏎'s entry: \(entry)")
        if item.target == .codexCLI {
            #expect(clicked.contains(.notice(codexNotice)), "no notice naming Codex: \(clicked)")
        } else {
            #expect(clicked == entry, "clicked: \(clicked)\n⌘⏎'s entry: \(entry)")
        }
        let text = Self.handedText(clicked)
        #expect(text.contains("alpha") && text.contains(Self.answer("alpha")), "\(text)")
        #expect(!button.isQuestionChat && Self.inserted(clicked).isEmpty, "the panel closes, nothing inserted: \(clicked)")
    }

    /// Each CLI opens as its interactive session, the prompt its first message, and with no model of ours (M4).
    @Test func cli_eachStartsInteractiveWithNoModel() {
        let started: [(String, [String]?)] = [("Claude Code", AgentKind.claude.terminalArguments()),
                                              ("Codex", ChatHandoff.codexArguments),
                                              ("Gemini CLI", AgentKind.gemini.terminalArguments())]
        #expect(started.map(\.1) == [["claude", "--"], ["codex", "--"], ["gemini", "-i"]], "\(started)")
        for (name, arguments) in started {
            #expect((arguments ?? []).allSatisfy { !Self.notInteractive.contains($0) }, "\(name): \(String(describing: arguments))")
        }
    }

    /// What is typed on the next question's line goes along, after the conversation, wherever the button goes.
    @Test func click_whatIsTypedOnTheLineGoesAlong() throws {
        let cases: [(Setup, String)] = [
            (Setup(provider: .anthropic, programs: Self.everyCLI, agent: .gemini), "Claude Code"),
            (Setup(provider: .openai, model: "gpt-5", programs: Self.everyCLI), "Codex"),
            (Setup(provider: .gemini, programs: Self.everyCLI), "agent gemini"),
            (Setup(provider: .anthropic, programs: [], apps: Self.bothApps), "open claude://code/new with the text"),
            (Setup(provider: .openai, model: "gpt-5", programs: [], apps: Self.bothApps), "open codex://threads/new with the text"),
        ]
        for (setup, handed) in cases {
            let c = try Self.conversation(setup, rounds: 2)
            Self.type("and four", c)
            let clicked = c.handOff(digit: 0)
            #expect(Self.handedOver(clicked) == [handed], "\(setup.provider) \(setup.model ?? ""): \(clicked)")
            let sent = Self.prompts(clicked).first ?? Self.links(clicked).first.flatMap { Self.linkText($0) } ?? ""
            #expect(sent.contains("alpha") && sent.contains(Self.answer("beta")) && sent.hasSuffix("and four"),
                    "\(setup.provider) \(setup.model ?? ""): \(clicked)")
        }
    }

    /// Only with an answer in, as before: not before a question is asked, not while its answer comes in, not once closed.
    @Test func button_onlyOnceTheAnswerIsIn() throws {
        let setup = Setup(provider: .openai, model: "gpt-5", programs: Self.everyCLI)
        let c = Self.composer(setup)
        #expect(c.continueTarget == nil && c.handOff(digit: 0).isEmpty, "nothing asked")
        _ = c.handleKeyDown(Self.at)
        Self.type("question", c)
        _ = c.handleKeyDown(Self.tab)
        Self.type("alpha", c)
        let id = try #require(Self.requestID(c.handleKeyDown(enterKey).effects))
        _ = c.receive(ConversionResult(versions: [CandidateLine("Answer al", isComplete: false)]), isFinal: false, id: id)
        #expect(c.continueTarget == nil && Self.panel(c, setup).chat?.continueButton == nil, "the answer coming in")
        _ = c.receive(ConversionResult(versions: [CandidateLine(Self.answer("alpha"))]), isFinal: true, id: id)
        #expect(c.continueTarget == .codexCLI, "the answer in: \(String(describing: c.continueTarget))")
        _ = c.handleKeyDown(escKey)
        #expect(c.continueTarget == nil && c.handOff(digit: 0).isEmpty, "closed")
    }

    // MARK: - No CLI: the maker's app (M5)

    struct AppCase: Sendable, CustomTestStringConvertible {
        var name: String
        var setup: Setup
        var target: Destination
        var says: String
        /// The app's link, and its parameter that carries the conversation.
        var link: String
        var parameter: String
        var testDescription: String { name }
    }

    static let appCases = [
        AppCase(name: "Claude API, no claude: the Claude app's Claude Code",
                setup: Setup(provider: .anthropic, programs: ["codex", "gemini"], apps: Self.bothApps, agent: .gemini),
                target: .claudeApp, says: "Claude Code", link: "claude://code/new", parameter: "q"),
        AppCase(name: "OpenAI's GPT, no codex: the Codex app",
                setup: Setup(provider: .openai, model: "gpt-4o", programs: ["claude", "gemini"], apps: Self.bothApps),
                target: .codexApp, says: "Codex", link: "codex://threads/new", parameter: "prompt"),
    ]

    /// The documented link with the whole conversation in it (as the web entries carry it); nothing on the clipboard.
    @Test(arguments: appCases)
    func app_theAppsLinkCarriesTheConversation(item: AppCase) throws {
        let button = try Self.conversation(item.setup), twin = try Self.conversation(item.setup)
        #expect(button.continueTarget == item.target, "\(String(describing: button.continueTarget))")
        Self.expectButton(on: button, item.setup, naming: item.says)
        let web = try #require(Self.links(twin.handOff(to: .claudeWeb)).first.flatMap { Self.linkText($0, "q") },
                               "the premise: the web entry carries the conversation")
        let clicked = button.handOff(digit: 0)
        #expect(Self.handedOver(clicked) == ["open \(item.link) with the text"], "\(clicked)")
        let url = try #require(Self.links(clicked).first, "nothing opened: \(clicked)")
        #expect(url.absoluteString.hasPrefix("\(item.link)?\(item.parameter)="), "\(url)")
        #expect(Self.linkText(url, item.parameter) == web, "\(url)\nthe web's: \(web)")
        #expect(!clicked.contains(.notice(button.chatMessages.pasteIt)), "\(clicked)")
        #expect(!button.isQuestionChat && Self.inserted(clicked).isEmpty, "the panel closes, nothing inserted: \(clicked)")
    }

    /// Too long for a link: the link without it, the conversation on the clipboard first, the paste notice, as a web
    /// entry then.
    @Test(arguments: appCases)
    func app_tooLongForALinkGoesOnTheClipboard(item: AppCase) throws {
        let long = String(repeating: "lorem ipsum ", count: 700) + "the end."
        let button = try Self.conversation(item.setup, answer: long), twin = try Self.conversation(item.setup, answer: long)
        let web = twin.handOff(to: .claudeWeb)
        try #require(Self.handedOver(web) == ["copy", "open https://claude.ai/new"], "the premise: too long for the web's link: \(web)")
        let copied = web.compactMap { if case let .copy(text) = $0 { text } else { nil } }
        let clicked = button.handOff(digit: 0)
        #expect(Self.handedOver(clicked) == ["copy", "open \(item.link)"], "\(clicked)")
        #expect(clicked.compactMap { if case let .copy(text) = $0 { text } else { nil } } == copied, "\(clicked)")
        #expect(Self.handedText(clicked).contains("the end."), "\(clicked)")
        #expect(clicked.contains(.notice(button.chatMessages.pasteIt)), "no paste notice: \(clicked)")
        #expect(!button.isQuestionChat && Self.inserted(clicked).isEmpty, "\(clicked)")
    }

    // MARK: - Neither: the maker's web chat

    struct WebCase: Sendable, CustomTestStringConvertible {
        var name: String
        var setup: Setup
        var target: Destination
        var says: String
        var testDescription: String { name }
    }

    /// Copying first in ⌘⏎'s list, so that going there isn't taken for the web chat (M3).
    static let copyFirst: [Destination] = [.copy, .claudeWeb, .chatgpt, .gemini]
    static let webCases = [
        WebCase(name: "Claude API: Claude on the web",
                setup: Setup(provider: .anthropic, continueIn: copyFirst, programs: ["codex", "gemini"], apps: [ChatHandoff.codexAppID]),
                target: .claudeWeb, says: "Claude"),
        WebCase(name: "OpenAI's GPT: ChatGPT",
                setup: Setup(provider: .openai, model: "gpt-4o", continueIn: copyFirst, programs: ["claude", "gemini"],
                             apps: [ChatHandoff.claudeAppID]),
                target: .chatgpt, says: "ChatGPT"),
        WebCase(name: "Gemini API: Gemini on the web",
                setup: Setup(provider: .gemini, continueIn: copyFirst, programs: ["claude", "codex"], apps: Self.bothApps),
                target: .gemini, says: "Gemini"),
    ]

    @Test(arguments: webCases)
    func web_neitherCLINorApp_theMakersWebChatAsCommandReturnsWebEntry(item: WebCase) throws {
        let button = try Self.conversation(item.setup), twin = try Self.conversation(item.setup)
        try #require(button.handoffShown.first == .copy, "the premise: \(button.handoffShown)")
        #expect(button.continueTarget == item.target, "\(String(describing: button.continueTarget))")
        Self.expectButton(on: button, item.setup, naming: item.says)
        let clicked = button.handOff(digit: 0), entry = twin.handOff(to: item.target)
        #expect(!clicked.isEmpty && clicked == entry, "clicked: \(clicked)\n⌘⏎'s entry: \(entry)")
        #expect(Self.handedText(clicked).contains(Self.answer("alpha")), "\(clicked)")
    }

    // MARK: - Unchanged

    /// The input method's own session's answers go on in that session, whatever provider is set.
    @Test func unchanged_aSessionsAnswerGoesOnInThatSession() throws {
        let cases: [(SessionAgent, Setup, String)] = [
            (.claude, Setup(provider: .anthropic, session: .claude, programs: Self.everyCLI, apps: Self.bothApps), "Claude"),
            (.codex, Setup(provider: .openai, model: "gpt-5", session: .codex, programs: Self.everyCLI, apps: Self.bothApps), "Codex"),
            (.antigravity, Setup(provider: .gemini, session: .antigravity, programs: Self.everyCLI), "Antigravity"),
            (.kiro, Setup(provider: .bedrock, session: .kiro, programs: Self.everyCLI.union(["kiro-cli"])), "Kiro"),
        ]
        for (agent, setup, name) in cases {
            let c = try Self.conversation(setup)
            #expect(c.continueTarget == .claudeSession, "\(agent): \(String(describing: c.continueTarget))")
            Self.expectButton(on: c, setup, naming: name)
            let clicked = c.handOff(digit: 0)
            if agent == .kiro {
                // Kiro: starts afresh with the conversation (owner 2026-12-15: its chat resumes without showing the rounds)
                #expect(Self.handedOver(clicked) == ["agent kiro"], "\(agent): \(clicked)")
                continue
            }
            #expect(Self.handedOver(clicked) == ["session"], "\(agent): \(clicked)")
            #expect(clicked.contains(.notice(Composer.ChatMessages.english.opened(agent))), "\(agent): \(clicked)")
        }
    }

    /// Another maker's model (or Apple's): ⌘⏎'s first, as today.
    @Test func unchanged_otherMakersGoWhereCommandReturnsFirstGoes() throws {
        let cases: [(String, Setup)] = [
            ("DeepSeek", Setup(provider: .openai, model: "deepseek-chat", baseURL: "https://api.deepseek.com/v1",
                               programs: Self.everyCLI, apps: Self.bothApps, agent: .gemini)),
            ("Qwen", Setup(provider: .openai, model: "qwen-max", programs: Self.everyCLI, apps: Self.bothApps, agent: .gemini)),
            ("Bedrock's Nova", Setup(provider: .bedrock, model: "amazon.nova-pro-v1:0", programs: Self.everyCLI, apps: Self.bothApps,
                                     agent: .gemini)),
            ("Apple's", Setup(provider: .apple, programs: Self.everyCLI, apps: Self.bothApps, agent: .gemini)),
        ]
        for (name, setup) in cases {
            let button = try Self.conversation(setup), list = try Self.conversation(setup)
            #expect(button.continueTarget == .geminiCLI && button.handoffShown.first == .geminiCLI, "\(name): \(button.handoffShown)")
            Self.expectButton(on: button, setup, naming: "Gemini CLI")
            let clicked = button.handOff(digit: 0)
            _ = list.handleKeyDown(Self.commandReturn)
            let listed = list.handOff(digit: 1)
            #expect(!clicked.isEmpty && clicked == listed, "\(name): clicked \(clicked)\n⌘⏎ then its first: \(listed)")
        }
    }

    /// ⌘⏎ shows the same list as without the maker's destination, its web entries in it and none of the button's own;
    /// its first entry still goes where it went.
    @Test func unchanged_commandReturnsListIsTheSame() throws {
        let cases: [(Setup, [Destination])] = [
            (Setup(provider: .openai, model: "gpt-5", programs: Self.everyCLI, apps: Self.bothApps),
             [.claudeCode, .geminiCLI, .claudeWeb, .chatgpt, .copy]),
            (Setup(provider: .anthropic, programs: ["gemini"], apps: Self.bothApps, agent: .gemini), [.geminiCLI, .claudeWeb, .chatgpt, .copy]),
            (Setup(provider: .openai, model: "gpt-5", programs: [], apps: Self.bothApps), [.claudeWeb, .chatgpt, .copy]),
            (Setup(provider: .gemini, programs: Self.everyCLI), [.claudeCode, .geminiCLI, .claudeWeb, .chatgpt, .copy]),
        ]
        for (setup, expected) in cases {
            let c = try Self.conversation(setup), twin = try Self.conversation(setup)
            let what = "\(setup.provider) \(setup.model ?? "")"
            #expect(c.handoffShown == expected, "\(what): \(c.handoffShown)")
            _ = c.handleKeyDown(Self.commandReturn)
            let names = expected.map { SessionText.shortName($0, picked: setup.agent, language: "en") }
            #expect(c.showsHandoff && Self.panel(c, setup).handoff?.choices.map(\.name) == names,
                    "\(what): \(String(describing: Self.panel(c, setup).handoff?.choices.map(\.name)))")
            let picked = c.handOff(digit: 1), entry = twin.handOff(to: expected[0])
            #expect(!picked.isEmpty && picked == entry, "\(what): ⌥1 \(picked)\nits entry: \(entry)")
        }
    }

    @Test func unchanged_theDefaultList() {
        #expect(ChatHandoff.defaultList == [.atAgent, .claudeCode, .geminiCLI, .kiroCLI, .customAgent, .claudeWeb, .chatgpt, .copy])
    }

    /// The button's own destinations are never offered by ⌘⏎ (or the settings' chips, `shownIndices`), even when a
    /// config lists them.
    @Test func unchanged_theButtonsOwnAreNeverInCommandReturnsList() throws {
        #expect(Destination.buttonOnly == [.codexCLI, .claudeApp, .codexApp])
        let listed: [Destination] = [.codexCLI, .claudeApp, .chatgpt, .codexApp, .copy]
        let all: (AgentKind) -> Bool = { _ in true }
        #expect(ChatHandoff.choices(listed, picked: .claude, installed: all) == [.chatgpt, .copy])
        #expect(ChatHandoff.choices([.codexCLI, .codexApp, .claudeApp], picked: .claude, installed: all) == [.copy])
        #expect(ChatHandoff.shownIndices(listed, picked: .claude, installed: all) == [2, 4])
        let setup = Setup(provider: .openai, model: "deepseek-chat", continueIn: listed, programs: Self.everyCLI, apps: Self.bothApps)
        let c = try Self.conversation(setup)
        #expect(c.handoffShown == [.chatgpt, .copy] && c.continueTarget == .chatgpt, "\(c.handoffShown)")
        let gpt = try Self.conversation(Setup(provider: .openai, model: "gpt-5", continueIn: listed, programs: Self.everyCLI))
        #expect(gpt.handoffShown == [.chatgpt, .copy] && gpt.continueTarget == .codexCLI, "\(gpt.handoffShown)")
    }

    /// Secure input on, or an app with no AI: the click is refused with the same notice as ⌘⏎'s entries; nothing leaves.
    @Test func unchanged_clickRefusedAsCommandReturnsEntriesAre() throws {
        let setups = [Setup(provider: .openai, model: "gpt-5", programs: Self.everyCLI),
                      Setup(provider: .anthropic, programs: [], apps: Self.bothApps)]
        let refusals: [(secure: Bool, noAI: String?)] = [(true, nil), (false, "No AI in this app")]
        for setup in setups {
            for (secure, noAI) in refusals {
                let c = try Self.conversation(setup)
                c.secureInputActive = { secure }
                c.aiRefusal = { noAI }
                let clicked = c.handOff(digit: 0)
                let said = secure ? Composer.ChatMessages.english.secureInput : noAI ?? ""
                #expect(clicked.contains(.notice(said)) && Self.handedOver(clicked).isEmpty, "\(clicked)")
                #expect(c.isQuestionChat, "the conversation should stay")
            }
        }
    }

    // MARK: - An AI command's conversation, the shell, a field

    /// An AI command's conversation (`@improve`, answered by the Claude API) goes on in Claude Code too, not in the
    /// @agent's agent ⌘⏎ starts with.
    @Test func aiCommand_anAICommandsConversationGoesOnInItsMakersCLI() async throws {
        let rig = QCRig(programs: ["claude", "gemini"]) { $0.agent = .gemini }
        let programs = rig.programs
        rig.c.providerContinue = ChatHandoff.maker(of: rig.config).map {
            ChatHandoff.continueDestination($0, program: programs.contains, app: { _ in false })
        }
        QCStubProtocol.enqueue(rig.host, .answer(AIDrafts.block(["Hello, world."])))
        await rig.pick("improve")
        await rig.type("helo wrld")
        await rig.key(enterKey)
        try #require(rig.c.isQuestionChat && rig.c.phase == .choosing, "the premise: @improve's conversation, \(rig.c.phase)")
        try #require(rig.c.handoffShown.first == .geminiCLI, "the premise: \(rig.c.handoffShown)")
        #expect(rig.c.continueTarget == .claudeCode, "\(String(describing: rig.c.continueTarget))")
        let model = PanelPresenter(config: rig.config, language: "en", terms: .mac, agent: .gemini).model(for: rig.c)
        #expect(model.chat?.continueButton?.label == "↗ Continue in Claude Code", "\(String(describing: model.chat?.continueButton))")
        let clicked = rig.c.handOff(digit: 0)
        #expect(Self.handedOver(clicked) == ["Claude Code"] && Self.handedText(clicked).contains("helo wrld"), "\(clicked)")
    }

    /// The shell opens the apps' links as links (as it does a web address), never as files.
    @Test func shell_theAppsLinksOpenAsLinks() {
        for link in ["claude://code/new?q=hello%20there", "codex://threads/new?prompt=hello%20there"] {
            #expect(SearchResult(name: "", path: link).webURL?.absoluteString == link, "\(link)")
        }
        #expect(SearchResult(name: "", path: "https://claude.ai/new?q=hello").webURL != nil)
        #expect(SearchResult(name: "", path: "/tmp/notes.txt").webURL == nil)
    }

    struct Started: Sendable {
        var arguments: [String]
        var prompt: String
    }

    struct FieldCase: Sendable, CustomTestStringConvertible {
        var name: String
        var provider: Provider
        var model: String?
        var programs: Set<String>
        var apps: Set<String>
        var agent: AgentKind = .claude
        var target: Destination
        var says: String
        /// What Terminal runs, the prompt after it; nil: a link opens instead.
        var arguments: [String]?
        /// The link's start and its parameter that carries the conversation.
        var link: String?
        var parameter: String?
        var testDescription: String { name }
    }

    static let fieldCases = [
        FieldCase(name: "OpenAI's GPT: Codex CLI", provider: .openai, model: "gpt-5", programs: ["claude", "codex"], apps: [],
                  target: .codexCLI, says: "Codex", arguments: ["codex", "--"]),
        FieldCase(name: "Claude API: Claude Code", provider: .anthropic, programs: ["claude", "gemini"], apps: [], agent: .gemini,
                  target: .claudeCode, says: "Claude Code", arguments: ["claude", "--"]),
        FieldCase(name: "Claude API, no claude: the Claude app", provider: .anthropic, programs: ["gemini"],
                  apps: [ChatHandoff.claudeAppID], agent: .gemini, target: .claudeApp, says: "Claude Code",
                  link: "claude://code/new", parameter: "q"),
        FieldCase(name: "OpenAI's GPT, no codex: the Codex app", provider: .openai, model: "gpt-5", programs: ["claude"],
                  apps: [ChatHandoff.codexAppID], target: .codexApp, says: "Codex", link: "codex://threads/new", parameter: "prompt"),
    ]

    /// In a field (M7): asked, answered by the provider (stubbed), the shell's click (`SessionEvent.handoff(0)`) starts
    /// the maker's CLI in Terminal with the conversation, or opens its app's link with it.
    @Test(arguments: fieldCases)
    func field_theButtonClickedInAFieldGoesOnWithTheMaker(item: FieldCase) async throws {
        try await withInterfaceLanguage("en") {
            let stub = "cbm-\(UUID().uuidString.lowercased()).test"
            QHAcceptanceURLProtocol.script(["Rust is a language."], for: stub)
            var config = Config.default
            config.uiLanguage = "en"
            config.setOrder([Language.chinese, .english])
            config.provider = item.provider
            config.anthropic = ProviderSettings(baseURL: "https://\(stub)")
            config.openai = ProviderSettings(model: item.model, baseURL: "https://\(stub)/v1")
            config.agent = item.agent
            let fixed = config, engine = FakeEngine(), programs = item.programs, apps = item.apps
            let converter = Converter(client: BedrockClient(session: QHAcceptanceURLProtocol.session()), loadConfig: { fixed },
                                      loadCredentials: { _ in throw CocoaError(.userCancelled) },
                                      loadKey: { _, _ in "sk-test" }, loadJargon: { _ in [] })
            var services = SessionServices(converter: converter, loadSettings: { fixed })
            services.levelOne = { .engine(engine) }
            services.agentInstalled = { kind, custom in kind.program(custom: custom).map(programs.contains) ?? false }
            services.appInstalled = { apps.contains($0) }
            let started = Locked<[Started]>(initialState: [])
            services.continueInAgent = { arguments, prompt in started.withLock { $0.append(Started(arguments: arguments, prompt: prompt)) } }
            let host = FakeHost(services: services)
            host.focus()
            host.composer.setInputMode(.english)
            host.press(FakeHost.at)
            host.type("question")
            host.press(FakeHost.tab)
            host.type("what is rust")
            host.press(FakeHost.enter)
            try #require(host.settle(timeout: 10) { host.composer.isQuestionChat && host.composer.phase == .choosing },
                         "the premise: answered, \(host.composer.phase)")
            #expect(host.composer.continueTarget == item.target, "\(String(describing: host.composer.continueTarget))")
            #expect(!host.composer.handoffChoices.contains { Destination.buttonOnly.contains($0) }, "\(host.composer.handoffChoices)")
            #expect(host.panel?.chat?.continueButton?.accessibilityLabel == "Continue in \(item.says)",
                    "\(String(describing: host.panel?.chat?.continueButton))")
            let before = host.opened.count
            host.send(.handoff(0))
            let ran = started.withLock { $0 }
            if let arguments = item.arguments {
                let first = try #require(ran.first, "nothing started in Terminal; opened \(host.opened)")
                #expect(ran.count == 1 && first.arguments == arguments, "\(ran.map(\.arguments))")
                #expect(first.prompt.contains("what is rust") && first.prompt.contains("Rust is a language."), "\(first.prompt)")
                #expect(host.opened.count == before, "\(host.opened)")
            } else {
                let opened = try #require(host.opened.dropFirst(before).last, "nothing opened; started \(ran.map(\.arguments))")
                let url = try #require(URL(string: opened), "\(opened)")
                #expect(Self.base(url) == item.link, "\(opened)")
                let text = Self.linkText(url, item.parameter) ?? ""
                #expect(text.contains("what is rust") && text.contains("Rust is a language."), "\(opened)")
                #expect(ran.isEmpty, "\(ran.map(\.arguments))")
            }
            #expect(!host.composer.isQuestionChat, "the panel should close")
        }
    }
}
