import Foundation

/// A problem to report (`@reportissue`, the input menu's "Report an Issue…", Settings → About): GitHub's page for
/// a new issue on the app's repository, opened in the browser with its title and a body filled in. The user reads
/// it there and clicks Submit (or doesn't): no account or key of theirs is used, and nothing is sent by the input
/// method itself.
///
/// The body says what happened, the steps to reproduce it and what was expected: the AI's draft (`written`, 0.7.8:
/// `IssueDraft`), else the template, the sentence as what happened and the event trace as the steps. Under it a few
/// diagnostics (`Diagnostics`): versions, the languages and the input scheme, which kind of AI provider (and a public model
/// by its id, `publicModel`, else "custom") and the action key, and how many commands of each kind there are; then the
/// app it was started in and the recent problems (`facts`), and the event trace (`trace`, `ReportTrace`). Nothing
/// personal: no file paths, no text typed but the user's own sentence, no keys, profile names or addresses, no names of
/// the user's commands, plugins or extensions. `lines` is what the panel shows before the page is opened.
public struct IssueReport: Equatable, Sendable {
    /// Where new issues are written.
    public static let newIssueAddress = "https://github.com/MicroZ-LLC/AllInOneIME/issues/new"
    /// The longest address made: GitHub answers 414 (URI too long) past about 8000 characters, and browsers vary;
    /// the trace is cut first, then the diagnostics, then the body, then the title. (No `labels`: GitHub answers 404
    /// when the user may not label issues, as anyone outside the project may not.)
    public static let maxURLLength = 6000
    /// The longest title kept, in Characters (GitHub's own limit is 256).
    public static let maxTitleLength = 200

    /// What the report says about this Mac and the settings. Each value is what may be shown; `init(config:…)`
    /// picks them from the settings, leaving out anything personal.
    public struct Diagnostics: Equatable, Sendable {
        public var appVersion: String
        /// "26.1" (macOS's version).
        public var macOS: String
        /// "arm64" (Apple silicon) or "x86_64" (Intel), with " (Rosetta)" for an Intel build on Apple silicon.
        public var architecture: String
        /// The config's `uiLanguage` ("en", "zh", …), or "system (en)", "system (zh-Hans)" … when it follows the system.
        public var interfaceLanguage: String
        /// Codes, in order: ["en", "zh"].
        public var inputLanguages: [String]
        /// The installed language packs with their versions: ["zh-pinyin 1.0.0"].
        public var languagePacks: [String]
        /// The provider's kind ("bedrock", "anthropic", …), always, and its model: a public model's id as it is
        /// (`publicModel`), else "custom"; nil when none is set.
        public var provider: String
        public var model: String?
        /// "enter", "optionTap", … or the name of a recorded key ("⌃⏎").
        public var actionKey: String
        public var customCommands: Int
        public var plugins: Int
        public var extensions: Int
        /// How many apps have settings of their own (`Config.appProfiles`): the number only, never which apps.
        public var appProfiles = 0
        /// Whether sensitive values are hidden from the AI (`Config.redaction`): on or off, nothing of what it hides.
        public var redaction: Bool
        /// How Chinese is typed and in which characters (`inputScheme(_:)`): "shuangpin (Microsoft), simplified"; nil: not
        /// said (made without the settings).
        public var inputScheme: String?

        public init(appVersion: String, macOS: String, architecture: String, interfaceLanguage: String,
                    inputLanguages: [String], languagePacks: [String], provider: String, model: String?, actionKey: String,
                    customCommands: Int, plugins: Int, extensions: Int, redaction: Bool = false) {
            self.appVersion = appVersion
            self.macOS = macOS
            self.architecture = architecture
            self.interfaceLanguage = interfaceLanguage
            self.inputLanguages = inputLanguages
            self.languagePacks = languagePacks
            self.provider = provider
            self.model = model
            self.actionKey = actionKey
            self.customCommands = customCommands
            self.plugins = plugins
            self.extensions = extensions
            self.redaction = redaction
        }

        /// From the settings and what the app knows of itself: only the kinds and counts above. The custom commands
        /// are counted, never named; the profile, region, base addresses and folders are left out; a model by its id
        /// only when it's a public model's (`publicModel`), else "custom".
        public init(config: Config, appVersion: String = AppVersion.string, macOS: String, architecture: String,
                    interfaceLanguage: String, languagePacks: [String], plugins: Int, extensions: Int) {
            let actionKey: String
            switch config.actionKey {
            // A recorded key's name is the app's own ("⌃⏎", "F5"), from the keys pressed.
            case let .shortcut(key): actionKey = key.name.count <= 16 ? key.name : "shortcut"
            default: actionKey = config.actionKey.rawName ?? "-"
            }
            self.init(appVersion: appVersion, macOS: macOS, architecture: architecture, interfaceLanguage: interfaceLanguage,
                      inputLanguages: config.inputLanguages.map(\.rawValue), languagePacks: languagePacks,
                      provider: config.provider.rawValue,
                      model: config.provider == .hosted || config.provider == .apple ? nil : config.settings(for: config.provider).model.map { IssueReport.publicModel($0) ?? "custom" },
                      actionKey: actionKey, customCommands: config.customCommands.count, plugins: plugins, extensions: extensions,
                      redaction: config.redaction.enabled)
            appProfiles = config.appProfiles.values.filter { !$0.isEmpty }.count
            inputScheme = Self.inputScheme(config)
        }

        /// The scheme Chinese is typed with (pinyin, shuangpin with its layout's name, zhuyin, wubi 86, quick) and the
        /// characters (simplified, or traditional with whose), as the settings have them: "shuangpin (Xiaohe),
        /// traditional (Taiwan)". Shape codes typed after "`" too, when they are on.
        public static func inputScheme(_ config: Config) -> String {
            let scheme = config.typedPinyin
            let name: String
            switch scheme {
            case .full: name = "pinyin"
            case .zhuyin: name = "zhuyin"
            case .wubi: name = "wubi 86"
            case .quick: name = "quick (sucheng)"
            default: name = "shuangpin (\(scheme.shuangpinName(in: "en")))"
            }
            let characters: String
            switch config.typedChinese {
            case .simplified: characters = "simplified"
            case .taiwan: characters = "traditional (Taiwan)"
            case .hongkong: characters = "traditional (Hong Kong)"
            }
            return name + ", " + characters + (config.typedShapeCode.map { ", shape codes \($0.rawValue)" } ?? "")
        }
    }

    /// One line, without control characters, at most `maxTitleLength` (the text after `@reportissue`, or the AI's).
    public var title: String
    public var diagnostics: Diagnostics
    /// The user's own sentence (the text after `@reportissue`), trimmed: what happened in the template; with the AI's
    /// draft, kept under "Reporter's words" when it isn't English (`IssueDraft.isEnglish`).
    public var sentence: String
    /// The AI's draft (`IssueDraft`): its sections, Markdown, without its title. Nil: the template.
    public var written: String?
    /// More facts under the diagnostics, a line each: the app the report was started in, the recent problems.
    public var facts: [String] = []
    /// The event trace (`ReportTrace.lines`), oldest first: the steps in the template, else under the diagnostics.
    public var trace: [String] = []

    /// `title` is also the sentence (the template's what happened).
    public init(title: String, diagnostics: Diagnostics) {
        self.init(title: title, sentence: title, diagnostics: diagnostics)
    }

    public init(title: String, sentence: String, diagnostics: Diagnostics, written: String? = nil, facts: [String] = [],
                trace: [String] = []) {
        self.title = Self.oneLine(title)
        self.sentence = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        self.diagnostics = diagnostics
        self.written = written
        self.facts = facts
        self.trace = trace
    }

    /// What goes with the issue besides its title and body, as the panel and Settings' sheet list it before it opens: the
    /// diagnostics (`lines`), the facts, and how many lines of the event trace there are (kinds only, no text).
    public func filledIn(_ t: InterfaceWords) -> [String] {
        let traced = trace.isEmpty ? [] : [t.tr("事件记录：\(trace.count) 条（只有种类，没有文字）", "Event trace: \(trace.count) lines (kinds only, no text)")]
        return lines + facts + traced
    }

    /// The diagnostics as the body lists them, and as the panel shows them first.
    public var lines: [String] {
        let d = diagnostics
        var lines: [String] = [
            "AllInOneIME: \(d.appVersion)",
            "macOS: \(d.macOS) (\(d.architecture))",
            "Interface language: \(d.interfaceLanguage)",
            "Input languages: " + (d.inputLanguages.isEmpty ? "-" : d.inputLanguages.joined(separator: ", ")),
            "Language packs: " + (d.languagePacks.isEmpty ? "none" : d.languagePacks.joined(separator: ", ")),
        ]
        if let scheme = d.inputScheme { lines.append("Input scheme: " + scheme) }
        lines += [
            "AI provider: \(d.provider)" + (d.model.map { " (\($0))" } ?? ""),
            "Hide sensitive info: " + (d.redaction ? "on" : "off"),
            "Action key: \(d.actionKey)",
            "Custom commands: \(d.customCommands), plugins: \(d.plugins), extensions: \(d.extensions)",
        ]
        return d.appProfiles > 0 ? lines + ["Apps with their own settings: \(d.appProfiles)"] : lines
    }

    /// The issue's text with all of `trace` and `written`, and the diagnostics `lines` (as many of them as fit: `url`).
    public func body(lines: [String]) -> String {
        body(Cut(trace: trace, lines: lines, written: written ?? sentence, words: sentence))
    }

    /// What of the report goes in the body, after the cuts `url` made (`cut…`: something was, "…" says so).
    struct Cut {
        var trace: [String]
        var traceCut = false
        var lines: [String]
        var linesCut = false
        /// The AI's draft, or the template's sentence; with the AI's, the user's own words (`sentence`) under it.
        var written: String
        var writtenCut = false
        var words: String
    }

    /// The template (`written` nil): what happened (the sentence, else a hint to write it), the trace as the steps,
    /// what was expected; or the AI's draft, the user's words under it when they aren't English, the trace with the
    /// diagnostics. Then the diagnostics: `lines` (the diagnostics' and the facts').
    func body(_ cut: Cut) -> String {
        let trace = (cut.traceCut ? ["…"] : []) + cut.trace
        let text = cut.written + (cut.writtenCut ? "…" : "")
        var sections: [String]
        if written == nil {
            sections = [
                "### What happened\n\n" + (text.isEmpty ? "<!-- What did you type or do, and what went wrong? A screenshot helps. -->" : text),
                "### Steps to reproduce\n\n" + (trace.isEmpty ? "<!-- What to do to see it again. -->"
                    : trace.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")),
                "### What you expected\n\n<!-- What should have happened instead? -->",
            ]
        } else {
            sections = [text]
            if !cut.words.isEmpty, !IssueDraft.isEnglish(sentence) {
                sections.append("### Reporter's words\n\n" + cut.words.split(separator: "\n", omittingEmptySubsequences: false)
                    .map { "> " + $0 }.joined(separator: "\n") + (cut.words.count < sentence.count ? "…" : ""))
            }
        }
        var diagnostics = (cut.lines + (cut.linesCut ? ["…"] : [])).map { "- " + $0 }
        if written != nil, !trace.isEmpty {
            diagnostics.append("- Event trace (oldest first, seconds before the report):")
            diagnostics += trace.map { "  - " + $0 }
        }
        sections.append("""
            ### Diagnostics

            <!-- Added by AllInOneIME: no other text you typed, no paths, keys or names of your commands. -->
            \(diagnostics.joined(separator: "\n"))
            """)
        return sections.joined(separator: "\n\n")
    }

    /// The new-issue page with the title and the body in it, no longer than `maxURLLength`: the trace is cut first (its
    /// oldest events), then the diagnostics (from the end), then the body (the user's words under the AI's draft, then
    /// the draft, from their ends), then the title; "…" says where.
    public var url: URL {
        var cut = Cut(trace: trace, lines: lines + facts, written: written ?? sentence, words: sentence), title = self.title
        func address() -> String {
            Self.newIssueAddress + "?title=" + LinkTemplate.encode(title) + "&body=" + LinkTemplate.encode(body(cut))
        }
        var made = address()
        while made.count > Self.maxURLLength, !cut.trace.isEmpty {
            cut.trace.removeFirst(max(1, cut.trace.count / 8))
            cut.traceCut = true
            made = address()
        }
        while made.count > Self.maxURLLength, !cut.lines.isEmpty {
            cut.lines.removeLast()
            cut.linesCut = true
            made = address()
        }
        while made.count > Self.maxURLLength, written != nil, !cut.words.isEmpty {  // the user's words under the AI's draft
            cut.words = String(cut.words.dropLast(max(1, cut.words.count / 8)))
            made = address()
        }
        while made.count > Self.maxURLLength, !cut.written.isEmpty {
            cut.written = String(cut.written.dropLast(max(1, cut.written.count / 8)))
            cut.writtenCut = true
            made = address()
        }
        while made.count > Self.maxURLLength, !title.isEmpty {
            title = String(title.dropLast(max(1, title.count / 4)))
            made = address()
        }
        return URL(string: made)!  // percent-encoded: always a valid address
    }

    /// `title` as one line: line breaks and tabs are spaces, other control characters go, the ends are trimmed, and
    /// it's cut to `maxTitleLength`.
    static func oneLine(_ text: String) -> String {
        let scalars = text.unicodeScalars.compactMap { scalar -> Unicode.Scalar? in
            if CharacterSet.newlines.contains(scalar) || scalar == "\t" { return " " }
            return scalar.properties.generalCategory == .control || scalar.properties.generalCategory == .format ? nil : scalar
        }
        let line = String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespaces)
        return String(line.prefix(maxTitleLength))
    }

    /// A model's id as it may go in a report, nil when it isn't a public model's (it's then "custom"). Allow-listed as a
    /// whole, not filtered: every part of the name must be known.
    /// - At most a known vendor before it: "anthropic/", "meta-llama/" (OpenRouter, Hugging Face), Bedrock's
    ///   "[region.]vendor." ("us.anthropic.").
    /// - The name: a known family ("claude", "gpt", "llama3.1": a family and its version run together), then parts
    ///   between "-" or "_", each a version, size or date ("4o", "3.8", "v1", "70b", "128k", "20251001", "k2"), a single
    ///   letter, or a known word ("mini", "flash", "haiku", "instruct", "latest" …: `modelWords`).
    /// - At most one tag after a colon: a number (Bedrock's ":0"), a size (":8b"), ":latest" or ":free".
    ///
    /// A fine-tuned model ("ft:…:acmecorp:…"), an ARN (an account, a profile's id), or any name with a part of its own
    /// ("gpt-4o-acmecorp-prod", "claude-acme-support", "o3-contoso-eastus") is "custom".
    public static func publicModel(_ value: String) -> String? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= 80, value.allSatisfy({ $0.isASCII }) else { return nil }
        var rest = Substring(value.lowercased())
        if let colon = rest.firstIndex(of: ":") {
            let tag = String(rest[rest.index(after: colon)...])
            guard tag == "latest" || tag == "free" || tag.allSatisfy(\.isNumber) && !tag.isEmpty || isSize(tag) else { return nil }
            rest = rest[..<colon]
        }
        if let slash = rest.firstIndex(of: "/") {
            guard knownVendors.contains(String(rest[..<slash])) else { return nil }
            rest = rest[rest.index(after: slash)...]
        } else {
            let parts = rest.split(separator: ".", maxSplits: 2, omittingEmptySubsequences: false)
            if parts.count == 3, bedrockRegions.contains(String(parts[0])), knownVendors.contains(String(parts[1])) {
                rest = parts[2]
            } else if parts.count >= 2, knownVendors.contains(String(parts[0])) {
                rest = rest[rest.index(rest.startIndex, offsetBy: parts[0].count + 1)...]
            }
        }
        let tokens = rest.split(separator: "-", omittingEmptySubsequences: false).flatMap { $0.split(separator: "_", omittingEmptySubsequences: false) }
        guard let first = tokens.first, !tokens.contains(where: \.isEmpty),
              let family = knownFamilies.filter({ first.hasPrefix($0) }).max(by: { $0.count < $1.count }) else { return nil }
        let version = first.dropFirst(family.count)
        guard version.isEmpty || isVersion(String(version)) else { return nil }
        guard tokens.dropFirst().allSatisfy({ isVersion(String($0)) || $0.count == 1 && $0.first!.isLetter || modelWords.contains(String($0)) })
        else { return nil }
        return value
    }

    /// A version, size or date: "4o", "3.8", "2.5", "v1", "k2", "r1", "70b", "0.5b", "128k", "a3b", "20251001", "2407", "8x7b".
    static func isVersion(_ token: String) -> Bool {
        token.range(of: #"^[a-z]?[0-9]+(\.[0-9]+)*[a-z]?$"#, options: .regularExpression) != nil
            || token.range(of: #"^[0-9]+x[0-9]+b$"#, options: .regularExpression) != nil
    }

    /// A model's size as a tag: "8b", "0.5b", "70b".
    static func isSize(_ tag: String) -> Bool { tag.range(of: #"^[0-9]+(\.[0-9]+)?[bm]$"#, options: .regularExpression) != nil }

    /// The words public models' names are made of, after their family.
    static let modelWords: Set<String> = [
        "mini", "nano", "micro", "tiny", "small", "medium", "large", "pro", "plus", "max", "ultra", "lite", "light", "flash",
        "turbo", "instruct", "chat", "latest", "preview", "exp", "experimental", "haiku", "sonnet", "opus", "coder", "code",
        "codex", "reasoner", "reasoning", "vision", "thinking", "base", "it", "omni", "audio", "realtime", "search", "long",
        "air", "oss", "luna", "embed", "embedding", "nemo", "saba", "versatile", "instant", "fast", "high", "low", "distill",
        "online", "image", "tts", "transcribe", "hf", "moe", "vl", "math", "next", "premier", "edge", "maverick", "scout",
    ]

    /// Public model vendors, as they prefix an id ("anthropic/claude-…", "us.anthropic.claude-…").
    static let knownVendors: Set<String> = [
        "anthropic", "openai", "google", "meta", "meta-llama", "mistral", "mistralai", "deepseek", "deepseek-ai", "qwen", "x-ai",
        "xai", "moonshotai", "z-ai", "zhipuai", "thudm", "cohere", "microsoft", "nvidia", "amazon", "ai21", "perplexity", "writer",
        "minimax", "baidu", "bytedance", "tencent", "01-ai", "nousresearch", "openrouter",
    ]
    /// Bedrock's cross-region prefixes ("us.anthropic.claude-…").
    static let bedrockRegions: Set<String> = ["us", "eu", "apac", "global", "jp", "au", "ca", "us-gov"]
    /// Public model families, as an id starts.
    static let knownFamilies: [String] = [
        "claude", "gpt", "chatgpt", "o1", "o3", "o4", "gemini", "gemma", "llama", "codellama", "mistral", "mixtral", "codestral",
        "ministral", "magistral", "devstral", "pixtral", "deepseek", "qwen", "qwq", "kimi", "moonshot", "glm", "chatglm", "grok",
        "command", "phi", "nova", "titan", "jamba", "palmyra", "sonar", "yi", "ernie", "doubao", "hunyuan", "minimax", "abab",
        "baichuan", "step", "hermes", "auto",
    ]
}
