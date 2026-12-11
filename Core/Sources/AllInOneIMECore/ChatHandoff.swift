import Foundation

/// Going on with an `@question` conversation elsewhere (`QuestionChat`): after the last round the panel allows
/// (`Config.questionRounds`), or at any round with ⌘⏎, it offers the coding agents installed here (the one `@agent` hands
/// to first, then the others), Claude, ChatGPT or Gemini on the web, or copying the conversation, picked with ⌥1–⌥9
/// (`Config.questionContinueIn` says which, in which order). The text goes to the service the user picks, as it was
/// shown: values hidden from our own requests (`Redaction`) are in it as they are, since the user chooses to send it
/// there.
public enum ChatHandoff {
    public enum Destination: String, Codable, CaseIterable, Equatable, Sendable {
        /// Whatever `@agent` hands to (`Config.agent`), by that agent's name: a list with it follows the agent picked
        /// (the default list starts with it). It stands for that agent's own entry in the same list, which is then left
        /// out. Never a choice itself: `choices` puts the agent's own in its place.
        case atAgent = "agent"
        /// Claude Code in Terminal, interactive, with the conversation as its first message, started as `@agent` starts
        /// it (`AgentKind.terminalArguments`).
        case claudeCode
        /// Gemini CLI, Kiro CLI and the custom agent (`Config.agentCommand`), likewise.
        case geminiCLI, kiroCLI, customAgent
        case claudeWeb
        case chatgpt
        case gemini
        /// The conversation on the clipboard, in Markdown.
        case copy
        /// The input method's own Claude Code session (`ClaudeSession`), where the questions went, in Terminal with all of
        /// it (`claude --resume`): offered first when questions go to it (`withSession`), never part of the list set.
        case claudeSession

        /// The one that starts `agent` in Terminal.
        public init(agent: AgentKind) {
            switch agent {
            case .claude: self = .claudeCode
            case .gemini: self = .geminiCLI
            case .kiro: self = .kiroCLI
            case .custom: self = .customAgent
            }
        }

        /// The coding agent it starts in Terminal; nil for the web and copying.
        public var agent: AgentKind? {
            switch self {
            case .claudeCode: return .claude
            case .geminiCLI: return .gemini
            case .kiroCLI: return .kiro
            case .customAgent: return .custom
            case .atAgent, .claudeWeb, .chatgpt, .gemini, .copy, .claudeSession: return nil
            }
        }
    }

    /// The list the choices come from when the config doesn't say: `@agent`'s agent, every agent, then Claude on the web,
    /// ChatGPT and copying. Gemini on the web can be added in the settings.
    public static let defaultList: [Destination] = [.atAgent, .claudeCode, .geminiCLI, .kiroCLI, .customAgent, .claudeWeb, .chatgpt, .copy]

    /// What the choices are when the config doesn't say (`defaultList`): the agent `@agent` hands to (`picked`) first, so
    /// ⌥1 is it, then the other agents (Claude Code, Gemini CLI, Kiro CLI, the custom one), each only when `installed`;
    /// then Claude on the web, ChatGPT and copying.
    public static func defaultChoices(picked: AgentKind, installed: (AgentKind) -> Bool) -> [Destination] {
        choices(nil, picked: picked, installed: installed)
    }

    /// The choices offered: `configured` (`Config.questionContinueIn`; nil: `defaultList`) as `shownIndices` has it, in its
    /// order, with `.atAgent` as `picked`'s own entry. Never none: copying is always possible.
    public static func choices(_ configured: [Destination]?, picked: AgentKind, installed: (AgentKind) -> Bool) -> [Destination] {
        let list = configured ?? defaultList
        let offered = shownIndices(list, picked: picked, installed: installed)
            .map { list[$0] == .atAgent ? Destination(agent: picked) : list[$0] }
        return offered.isEmpty ? [.copy] : offered
    }

    /// The entries of `list` offered now, by place: each once; an agent only when `installed`; `.atAgent` when `picked`
    /// is, and with it in the list `picked`'s own entry is left out (`.atAgent` stands for it).
    public static func shownIndices(_ list: [Destination], picked: AgentKind, installed: (AgentKind) -> Bool) -> [Int] {
        let follows = list.contains(.atAgent)
        var seen = Set<Destination>()
        return list.indices.filter { index in
            let entry = list[index]
            if entry == .atAgent {
                return installed(picked) && seen.insert(Destination(agent: picked)).inserted
            }
            if entry == .claudeSession { return false }  // offered on its own (`withSession`), not from the list
            if let kind = entry.agent, (follows && kind == picked) || !installed(kind) { return false }
            return seen.insert(entry).inserted
        }
    }

    /// `list` after an edit in Settings of the entries it offers (`shown`, as `shownIndices` found them): `edited` is
    /// what they are now, reordered, one taken out or one added (at the end). The entries not offered (an agent not
    /// installed right now, the agent `.atAgent` stands for) keep their places; only one taken out goes (and any other
    /// copy of it). `.atAgent` taken out takes the entry it stands for now, `picked`'s own, with it, as a copy of it:
    /// otherwise that agent would be back in its place and ⌥1 wouldn't change.
    public static func edited(_ list: [Destination], shown: [Int], to edited: [Destination], picked: AgentKind? = nil) -> [Destination] {
        let before = shown.map { list[$0] }
        var removed = Set(before).subtracting(edited)
        if removed.contains(.atAgent), let picked { removed.insert(Destination(agent: picked)) }
        var order = edited.filter(before.contains)[...]
        var result: [Destination] = []
        for (index, entry) in list.enumerated() where !removed.contains(entry) {
            result.append(shown.contains(index) ? order.popFirst() ?? entry : entry)
        }
        return result + order + edited.filter { !before.contains($0) }
    }

    /// `choices` when the questions go to the input method's session on `agent` (Claude Code, Codex, Antigravity, Kiro
    /// CLI): going on in that session first, and the agent no longer as a new session of its own (the session has the
    /// conversation already; Codex and Antigravity are no `@agent` agents, so none is left out for them).
    public static func withSession(_ choices: [Destination], agent: SessionAgent = .claude) -> [Destination] {
        let own = agent.agentKind.map(Destination.init(agent:))
        return [.claudeSession] + choices.filter { $0 != own && $0 != .claudeSession }
    }

    /// Whether `kind` can be offered: its program (`AgentKind.program`, a custom one's from `config.agentCommand`) is on
    /// this Mac, as `program` finds it. A custom agent without a command never is.
    public static func installed(_ kind: AgentKind, in config: Config, program: (String) -> Bool) -> Bool {
        kind.program(custom: config.agentCommand).map(program) ?? false
    }

    // MARK: - The text

    /// What ends the conversation handed over, before the follow-up typed (if any).
    public static let continuation = "Let's continue this discussion."

    /// The conversation in Markdown: "**Q:** …" and "**A:** …" paragraphs, oldest first (rounds without an answer
    /// yet have only their question), the versions a round offered as a numbered list after its answer. `selection`:
    /// the text selected in the field that the first question was about, as a quoted block before them ("**Selected
    /// text:**", then each of its lines after "> "); `screenshot`: the text read in a screenshot it was about, likewise
    /// ("**Screenshot text:**"), as it was read.
    public static func markdown(_ rounds: [QuestionChat.Round], selection: String? = nil, screenshot: String? = nil) -> String {
        let blocks = [quoted("Selected text", selection), quoted("Screenshot text", screenshot)].compactMap { $0 }
        return (blocks + rounds.flatMap { round -> [String] in
            let answer = round.answer.trimmingCharacters(in: .whitespacesAndNewlines)
            // The versions it offered (`QuestionChat.Drafts`), numbered, so that where it goes on knows them too.
            let versions = round.versions.enumerated().map { place, version in
                "\(place + 1). " + version.replacingOccurrences(of: "\n", with: "\n   ")
            }
            let reply = answer.isEmpty && versions.isEmpty ? [] : ["**A:**" + (answer.isEmpty ? "" : " " + answer)]
            return ["**Q:** " + round.question.trimmingCharacters(in: .whitespacesAndNewlines)] + reply
                + (versions.isEmpty ? [] : [versions.joined(separator: "\n")])
        }).joined(separator: "\n\n")
    }

    /// `text` as a quoted block after "**`title`:**" (nil: none, or nothing but spaces).
    static func quoted(_ title: String, _ text: String?) -> String? {
        text.map { $0.trimmingCharacters(in: .newlines) }.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }.map {
            "**\(title):**\n\n" + $0.components(separatedBy: "\n").map { $0.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n")
        }
    }

    /// The first message of the conversation where it goes on: the selected text and the screenshot's text it was about
    /// (if any), the rounds, "Let's continue this discussion.", and the follow-up typed, if any. `guide`: the path of
    /// AllInOneIME's user guide, for a coding agent and a conversation about AllInOneIME (`guideNote`), before
    /// "Let's continue this discussion.".
    public static func prompt(_ rounds: [QuestionChat.Round], followUp: String = "", selection: String? = nil,
                              screenshot: String? = nil, guide: String? = nil) -> String {
        let next = followUp.trimmingCharacters(in: .whitespacesAndNewlines)
        return markdown(rounds, selection: selection, screenshot: screenshot) + (guide.map { "\n\n" + guideNote($0) } ?? "")
            + "\n\n" + continuation + (next.isEmpty ? "" : "\n\n" + next)
    }

    /// What a coding agent is told of a conversation about AllInOneIME (`UserGuide.isAbout`): where the app's user guide
    /// is (`Converter.userGuideFile`). It reads files, so it gets the whole guide instead of @question's excerpts; the web
    /// can't read the Mac's files, and gets neither.
    public static func guideNote(_ path: String) -> String {
        "AllInOneIME's user guide is at \(path): read it for questions about AllInOneIME (its settings, keys and commands)."
    }

    /// What "copy" puts on the clipboard: the selected text and the screenshot's text (if any), the rounds, and the
    /// follow-up typed as the next question.
    public static func copied(_ rounds: [QuestionChat.Round], followUp: String = "", selection: String? = nil,
                              screenshot: String? = nil) -> String {
        let next = followUp.trimmingCharacters(in: .whitespacesAndNewlines)
        return markdown(rounds + (next.isEmpty ? [] : [QuestionChat.Round(question: next, answer: "")]), selection: selection,
                        screenshot: screenshot)
    }

    // MARK: - Where it goes

    /// The longest web address that carries the conversation (`?q=`); a longer one goes on the clipboard instead.
    public static let maxURLLength = 6000

    /// What picking `destination` does with `prompt` (`prompt(_:followUp:)`), and `copied` for copying.
    public enum Action: Equatable, Sendable {
        /// Start `agent` in Terminal with `prompt` as its first message, as `@agent` starts it.
        case agent(AgentKind, prompt: String)
        /// Open `url`; with `clipboard`, that text is put on the clipboard first, to paste there.
        case open(URL, clipboard: String?)
        /// Put `text` on the clipboard.
        case copy(String)
    }

    /// `atAgent`: the agent `.atAgent` stands for, `@agent`'s when it's installed (`Composer.pickedAgent`); nil, and
    /// `.atAgent` does nothing (nil). Every other destination has its action.
    public static func action(_ destination: Destination, prompt: String, copied: String, atAgent: AgentKind? = nil) -> Action? {
        switch destination {
        case .atAgent: return atAgent.map { .agent($0, prompt: prompt) }
        case .claudeCode: return .agent(.claude, prompt: prompt)
        case .geminiCLI: return .agent(.gemini, prompt: prompt)
        case .kiroCLI: return .agent(.kiro, prompt: prompt)
        case .customAgent: return .agent(.custom, prompt: prompt)
        case .claudeWeb: return web("https://claude.ai/new", prompt)
        case .chatgpt: return web("https://chatgpt.com/", prompt)
        // No way to fill its message box from the address that works reliably.
        case .gemini: return .open(URL(string: "https://gemini.google.com/app")!, clipboard: prompt)
        case .copy: return .copy(copied)
        // The session has the conversation: nothing to take along but the next question (`Composer.handOff`).
        case .claudeSession: return nil
        }
    }

    /// `base` with `?q=` and the text, when that is no longer than `maxURLLength`; else `base`, the text on the clipboard.
    static func web(_ base: String, _ text: String) -> Action {
        if let encoded = text.addingPercentEncoding(withAllowedCharacters: queryAllowed), base.count + 3 + encoded.count <= maxURLLength,
           let url = URL(string: base + "?q=" + encoded) {
            return .open(url, clipboard: nil)
        }
        return .open(URL(string: base)!, clipboard: text)
    }

    /// The characters left as they are in a query's value: unreserved ones only (`&`, `+`, `=`, `#` … are encoded).
    static let queryAllowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
}
