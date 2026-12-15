import Foundation

/// What a text field's session says around the composer, in the interface language it is given (`language`, an
/// `InterfaceLanguage` code: "zh-Hans", "en" …), the same on every platform: the hint under a draft, the lines above the
/// candidate panel's rows, how a long text is shortened in it, an `@open` row, the names of where a conversation can go
/// on, and the small rules the menus and the settings share. Pure: the composer's state, the config and the interface
/// language in, text out; it never reads the process's language (`UIText.language`).
public enum SessionText {
    // MARK: - Shortened text

    /// The start of a selection on one line, for the panel: its first `limit` characters, line breaks shown as "↵".
    public static func selectionPreview(_ text: String, limit: Int = 60) -> String {
        let line = text.split(omittingEmptySubsequences: true, whereSeparator: \.isNewline).joined(separator: " ↵ ")
            .trimmingCharacters(in: .whitespaces)
        return line.count > limit ? String(line.prefix(limit)) + "…" : line
    }

    /// A long answer as the panel shows it (the whole text is inserted).
    public static func preview(_ text: String, limit: Int = 280) -> String {
        text.count > limit ? String(text.prefix(limit)) + "…" : text
    }

    /// An `@open` result's row, as you type and after ⏎: its name in the interface language (计算器 in a
    /// Chinese one), and where it is: 「应用」 (an app, as `terms` tells them), or its folder (a folder's ends in "/"),
    /// after 「内容 · 」 when it was found by what is in it, and that ⏎ shows it in the file manager where it does
    /// (`SearchResult.reveals`). A web address says it opens in the browser. Names without control or bidi characters
    /// (`CandidateParser.stripControls`): a file's name can't pass for another.
    public static func openRow(_ result: SearchResult, language: String,
                               terms: PlatformTerms = Platform.current.terms) -> (text: String, comment: String) {
        let t = InterfaceWords(language: language)
        func shown(_ text: String) -> String { CandidateParser.stripControls(text, removing: true) }
        if result.webURL != nil { return (shown(result.name), t.tr("在浏览器中打开", "open in the browser", key: "openRow.inBrowser")) }
        let folder = abbreviatingHome((result.path as NSString).deletingLastPathComponent)
        var place = terms.isApp(result.path) ? t.tr("应用", "app")
            : result.isFolder && !folder.hasSuffix("/") ? folder + "/" : folder
        if result.reveals { place += " · " + revealWord(t, terms: terms) }
        // The Chinese name is the simplified one: Traditional Chinese has Finder's name, as the other languages.
        return (shown(InterfaceLanguage.isSimplifiedChinese(language) ? result.chineseName ?? result.name : result.name),
                shown(result.matchedContent ? t.tr("内容", "content") + " · " + place : place))
    }

    /// What ⏎ does to a result: opens it, or shows it in the file manager (`SearchResult.reveals`). The Mac's
    /// `FileOpenPolicy.label` says it with this too.
    public static func openAction(_ result: SearchResult, _ t: InterfaceWords, terms: PlatformTerms) -> String {
        result.reveals ? revealWord(t, terms: terms) : t.tr("打开", "open")
    }

    /// What ⏎ does to a result it shows in the file manager rather than opens (`SearchResult.reveals`).
    static func revealWord(_ t: InterfaceWords, terms: PlatformTerms) -> String {
        terms.device == .mac ? t.tr("在访达中显示", "Show in Finder") : t.tr("在文件资源管理器中显示", "Show in File Explorer")
    }

    /// `path` with the home folder written "~".
    static func abbreviatingHome(_ path: String) -> String {
        #if canImport(Darwin)
        return (path as NSString).abbreviatingWithTildeInPath
        #else
        // swift-corelibs-foundation has no abbreviatingWithTildeInPath: the same, by hand.
        let home = CorePaths.home.path
        guard !home.isEmpty, home != "/" else { return path }
        if path == home { return "~" }
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
        #endif
    }

    // MARK: - The selection a command is written on

    /// Whether the field's selection, as it reports it now (`now`), is still the one a command was started on
    /// (`reported`) in `current`: the same range, or, in an app that tells no field (`FieldInfo.tellsNoField`: WeChat), a
    /// caret right after it. There the Mac shell marks the selected text in its place during the key that starts the
    /// command (its page would act on the key itself) and commits it as it was: the text stays, and the field's selection
    /// collapses to a caret at its end, a change the user didn't make. Any other range (a click elsewhere, a caret at its
    /// start, another selection), or that caret in any other app (nothing marks the selection there), is one: the
    /// command is given up.
    public static func selectionUnchanged(_ now: Range<Int>?, reported: Range<Int>?, in current: FieldInfo) -> Bool {
        guard now != reported else { return true }
        guard current.tellsNoField, let reported, !reported.isEmpty else { return false }
        return now == reported.upperBound..<reported.upperBound
    }

    // MARK: - Inserting after a selection

    /// What of `text` goes in after `selection` and where (at the selection's end, in UTF-16), when `text` starts with
    /// it and the field told where it is; nil otherwise (it's replaced). It starts with it in its very UTF-16 units, as
    /// well as at a character's end: `hasPrefix` alone compares by canonical equivalence, so a selection in another
    /// normalization form (Finder's NFD names, Hangul as jamo) would be cut by a length that isn't the result's, inside
    /// a character or past its end (an NSRangeException).
    public static func afterSelection(_ text: String, _ selection: Composer.Selection) -> (text: String, at: Int)? {
        guard let range = selection.range, !selection.text.isEmpty, text.hasPrefix(selection.text),
              text.utf16.starts(with: selection.text.utf16) else { return nil }
        let rest = (text as NSString).substring(from: (selection.text as NSString).length)
        guard !rest.isEmpty else { return nil }
        return (rest, range.upperBound)
    }

    /// Whether a field didn't take `result` in place of `selection` (`Composer.Effect.replaceSelection`), as `read` tells
    /// the field's text in a range (UTF-16; nil: it doesn't say): the selection's text still where it was, and the result
    /// not there. Nil where that can't be told: no range (read with Accessibility), an empty selection, a result that
    /// starts with it as `afterSelection` has it (in its very units: only the rest goes in, after it; one that starts with
    /// it only in another normalization form replaces it, and is told), the same text, a range no Int can end (a buggy
    /// field's, near Int.max), or the field doesn't say.
    public static func selectionNotReplaced(_ selection: Composer.Selection, by result: String,
                                            read: (Range<Int>) -> String?) -> Bool? {
        guard let range = selection.range, !selection.text.isEmpty,
              !(result.hasPrefix(selection.text) && result.utf16.starts(with: selection.text.utf16)) else { return nil }
        let start = range.lowerBound
        func readFromStart(_ count: Int) -> String? { count <= Int.max - start ? read(start..<start + count) : nil }
        guard let there = readFromStart(selection.text.utf16.count) else { return nil }
        guard there == selection.text else { return false }
        guard let resultThere = readFromStart(result.utf16.count) else { return nil }
        return resultThere != result
    }

    // MARK: - Notices

    /// How long a notice stays up: by its length, and longer for what the user has to act on.
    public static func noticeDuration(_ text: String, long: Bool) -> TimeInterval {
        long ? 12 : min(5, 1.2 + Double(text.count) * 0.06)
    }

    /// Whether `config` has a language to translate `input` into other than its own (Chinese in the characters it is
    /// written in, `Config.writtenLanguage`).
    public static func hasTranslationTarget(for input: String, config: Config) -> Bool {
        let own = config.writtenLanguage(of: input)
        return config.outputLanguages.contains { !$0.isSame(as: own) }
    }

    // MARK: - The panel's lines

    /// The hint under a pending draft: "单按 ⌥ → 翻译成英文 / 改写", "Tap ⌥ → translate to English / rewrite" …, with the
    /// keys as `terms` name them.
    public static func draftHint(_ composer: Composer, config: Config, language: String,
                                 terms: PlatformTerms = Platform.current.terms) -> String {
        guard let command = composer.draftCommand else { return "" }  // a draft always starts with one
        let t = InterfaceWords(language: language)
        let key = composer.actionKey, paste = terms.paste
        let how = key != .space ? t.name(key, terms: terms)
            : composer.spaceActs ? t.name(ActionKey.space, terms: terms) : t.tr("连按两次空格", "Space twice")
        // A snippet: what it will insert, with the blanks typed so far.
        if let preview = composer.snippetPreview { return "\(how) → “" + selectionPreview(preview, limit: 80) + "”" }
        // On the selection: what the action key does with it; `@improve` / `@translate` with something typed rewrite it as asked.
        if let selected = composer.selectionInUse {
            let other = (command.preset?.other).flatMap { Command.preset($0, in: composer.commands)?.name }
            if command.kind == .convert,
               !WritingMode.parse(command, composer.sentText, trigger: composer.commandTrigger, offered: other).text.isEmpty {
                return "\(how) → " + t.tr("按你写的要求改选中的文字", "rewrite the selection as you asked")
            }
            let text = composer.sentText.isEmpty ? selected : composer.sentText
            return "\(how) → " + t.action(command, input: config.language(of: text), config: config, draft: composer.draft, terms: terms,
                                          text: text, commands: composer.commands)
        }
        // @reply with nothing to reply to yet: what it takes.
        if command == .reply, composer.sentText.isEmpty, composer.attachment == nil {
            return t.tr("回复对方：\(paste) 粘贴消息或截图", "Reply: \(paste) their message or a screenshot")
        }
        // A screenshot being read: the action key waits for it.
        if composer.readingScreenshot { return composer.messages.reply.reading }
        // A command with nothing after it yet: what to do (the action key alone only hints); with a screenshot or a
        // message attached, what the action key does with it.
        if composer.sentText.isEmpty, composer.attachment == nil {
            return t.tr("写点内容，或按 \(paste) 粘贴", "Write something, or \(paste) to paste")
        }
        // Japanese (pasted) is no input language: told by the text itself (`Language.isJapanese`).
        let japanese = Language.isJapanese(composer.sentText) ? composer.sentText : nil
        return "\(how) → " + t.action(command, input: config.language(of: composer.sentText), config: config, draft: composer.draft,
                                       terms: terms, text: japanese, commands: composer.commands)
    }

    /// The instructions the results shown were refined with, oldest first ("Refined: shorter · more formal"); Esc goes
    /// back one. Nil before any.
    public static func refineHeader(_ composer: Composer, language: String) -> String? {
        let history = composer.refineHistory
        guard composer.isLevelTwo, !history.isEmpty, !composer.isQuestionChat else { return nil }
        let steps = history.map { preview($0, limit: 30) }.joined(separator: " · ")
        return InterfaceWords(language: language).tr("已修改：", "Refined: ") + steps
    }

    /// The lines about what the draft has attached (`Composer.attachment`): a screenshot being read, or read (two: on
    /// this device, as `terms` call it, and only its text is sent), the message copied into `@reply`, or the window in
    /// front being read, then what was read (`FrontContext.chip`, and Finder's files' text going too:
    /// `FrontContext.contentsNote`); none without.
    public static func attachmentHeader(_ composer: Composer, language: String,
                                        terms: PlatformTerms = Platform.current.terms) -> [String] {
        let t = InterfaceWords(language: language)
        switch composer.attachment {
        case .screenshot(.recognizing)?:
            return [composer.messages.reply.reading]
        case let .screenshot(.ready(text))? where composer.sendsScreenshotImage:
            return [screenshotSent(text, language: language)]
        case let .screenshot(.ready(text))?:
            let lines = text.lineCount
            switch terms.device {
            case .mac:
                return [t.tr("截图 · \(lines) 行（本机识别）", "Screenshot · \(lines) lines (read on this Mac)"),
                        t.tr("图片不会离开这台 Mac，只发送认出的文字", "The image stays on this Mac; only its text is sent")]
            case .pc:
                return [t.tr("截图 · \(lines) 行（本机识别）", "Screenshot · \(lines) lines (read on this PC)"),
                        t.tr("图片不会离开这台电脑，只发送认出的文字", "The image stays on this PC; only its text is sent")]
            }
        case let .copiedText(message)?:
            let count = message.count
            return [t.tr("复制的消息 · \(count) 字", "Copied message · \(count) characters")]
        case .front(.reading)?:
            return [FrontContext.reading(t)]
        case let .front(.ready(front))?:
            return [front.chip(t, limit: FrontContext.limit(composer.provider))] + (front.contentsNote(t).map { [$0] } ?? [])
        case nil:
            return []
        }
    }

    /// The line under the command being written on the selection (`Composer.selection`): what it works on, with its
    /// start and length; or that the command doesn't use it, or that it's too long (either way it's left as it is).
    public static func selectionHeader(_ composer: Composer, language: String) -> String? {
        guard let selection = composer.selection?.text else { return nil }
        let t = InterfaceWords(language: language)
        let count = selection.count
        if composer.selectionTooLong {
            return t.tr("选中的文字太长（\(count) 字，最多 \(Composer.maxSelectionLength) 字），命令不用它",
                        "The selection is too long (\(count) characters, \(Composer.maxSelectionLength) at most): not used")
        }
        if let command = composer.draftCommand, !Composer.usesSelection(command) {
            return t.tr("@\(command.name) 不用选中的文字，它保持原样", "@\(command.name) doesn't use the selection; it stays as it is")
                .replacingOccurrences(of: "@", with: composer.commandTrigger)
        }
        return t.tr("对选中的文字：“\(selectionPreview(selection))”（\(count) 字）",
                    "On the selection: “\(selectionPreview(selection))” (\(count) characters)")
    }

    /// What is being typed, for the panel's input line (nothing is marked in the field: `InputSession+Preedit.swift`):
    /// the composer's composition (`Composer.markedText`: pinyin with its syllables apart, "improve › ok" for a
    /// command's draft), with its caret (`Composer.markedCursor`) while it's written, none once it's sent, nor while the
    /// pinyin's candidates are browsed (`Composer.hidesPinyinCaret`). Nil: nothing.
    public static func panelInput(_ composer: Composer) -> PanelModel.Input? {
        let text = composer.markedText
        guard !text.isEmpty else { return nil }
        guard !composer.isLevelTwo, !composer.hidesPinyinCaret else { return PanelModel.Input(text: text, caret: nil) }
        return PanelModel.Input(text: text, caret: min(max(composer.markedCursor, 0), text.count))
    }

    /// The candidate panel's footer while pinyin is typed in Translate as You Type: what ⏎ and ⇧⏎ do, the keys as `terms`
    /// name them.
    public static func translateModeFooter(_ composer: Composer, language: String,
                                           terms: PlatformTerms = Platform.current.terms) -> String? {
        guard composer.inModeComposition, let target = composer.translateMode?.target else { return nil }
        let t = InterfaceWords(language: language)
        let name = t.name(target), enter = terms.enter, shiftEnter = terms.shiftEnter
        return t.tr("空格 选词 · \(enter) 翻译成\(name)上屏 · \(shiftEnter) 原文上屏",
                    "Space picks · \(enter) translate to \(name) and insert · \(shiftEnter) as typed")
    }

    // MARK: - An @question conversation

    /// A destination's name in the panel and the settings: an agent by its name ("Claude Code", "Gemini CLI" …; the custom
    /// one's from `custom`, its command), `.atAgent` by `picked`'s ("@agent's agent (Gemini CLI)"), `.claudeSession` by
    /// `session`'s (the session the questions go to, `Config.questionSessionAgent`).
    public static func name(_ destination: ChatHandoff.Destination, picked: AgentKind = .claude, custom: [String] = [],
                            session: SessionAgent = .claude, language: String) -> String {
        let t = InterfaceWords(language: language)
        switch destination {
        case .atAgent, .claudeCode, .geminiCLI, .kiroCLI, .customAgent:
            return shortName(destination, picked: picked, custom: custom, session: session, language: language)
        case .claudeSession:
            let name = session.displayName
            return t.tr("在 \(name) 里接着聊（同一个会话）", "Continue in \(name) (the same session)")
        case .claudeWeb: return t.tr("Claude 网页版", "Claude (web)")
        case .chatgpt: return t.tr("ChatGPT 网页版", "ChatGPT (web)")
        case .gemini: return t.tr("Gemini 网页版", "Gemini (web)")
        case .copy: return t.tr("复制对话", "Copy the conversation")
        case .codexCLI, .claudeApp, .codexApp:
            return shortName(destination, picked: picked, custom: custom, session: session, language: language)
        }
    }

    /// A destination's short name, for the panel's choices and the settings' chips (the agent by its name, the web ones
    /// are the web's; "Copy" copies the conversation).
    public static func shortName(_ destination: ChatHandoff.Destination, picked: AgentKind = .claude, custom: [String] = [],
                                 session: SessionAgent = .claude, language: String) -> String {
        let t = InterfaceWords(language: language)
        switch destination {
        case .atAgent:
            let name = picked.displayName(custom: custom)
            return UIText.triggered(t.tr("@agent 的 agent（\(UIText.verbatim(name))）", "@agent's agent (\(UIText.verbatim(name)))"))
        case .claudeCode, .geminiCLI, .kiroCLI, .customAgent: return destination.agent?.displayName(custom: custom) ?? ""
        case .claudeSession:
            let name = session.displayName
            return t.tr("\(name)（接着这个会话）", "\(name) (this session)")
        case .claudeWeb: return "Claude"
        case .chatgpt: return "ChatGPT"
        case .gemini: return "Gemini"
        case .copy: return t.tr("复制", "Copy")
        case .codexCLI: return SessionAgent.codex.displayName
        case .claudeApp: return t.tr("Claude Code（Claude 桌面版）", "Claude Code (Claude app)")
        case .codexApp: return t.tr("Codex 桌面版", "Codex app")
        }
    }

    // MARK: - Menus and settings

    /// An input language as the menu and the settings name it: "中文", "英文"; Chinese typed in Traditional
    /// characters (`chinese`, `Config.typedChinese`) "中文（繁體）".
    public static func inputName(_ input: Language, language: String, chinese: ChineseCharacters = .simplified) -> String {
        let t = InterfaceWords(language: language)
        guard input == .chinese else { return t.name(input) }
        return chinese.isTraditional ? t.tr("中文（繁體）", "Chinese (Traditional)") : t.tr("中文", "Chinese", key: "inputLanguage.chinese")
    }

    /// The name of `input` in the interface language `language`: a language's (`inputName(_:language:chinese:)`), or Code's
    /// with its coding language (`coding`, the pack's title: "Code (Python)"; nil: "Code").
    public static func inputName(_ input: Input, language: String, coding: String?, chinese: ChineseCharacters = .simplified) -> String {
        guard input == .code else { return input.language.map { inputName($0, language: language, chinese: chinese) } ?? "" }
        let t = InterfaceWords(language: language)
        return coding.map { t.tr("代码（\($0)）", "Code (\($0))") } ?? t.tr("代码", "Code")
    }

    /// Turns a preset on or off, keeping the user's order: one turned on goes last.
    public static func toggled(_ name: String, in current: [String]) -> [String] {
        let enabled = RewriteStyle.resolve(current).map(\.name)
        if enabled.contains(name) { return enabled.filter { $0 != name } }
        return enabled + [name]
    }

    /// `languages` with `language` removed, or added at the end; the last one stays.
    public static func toggled(_ language: Language, in languages: [Language]) -> [Language] {
        if languages.contains(language) { return languages == [language] ? languages : languages.filter { $0 != language } }
        return languages + [language]
    }
}

extension SessionText {
    /// A screenshot whose image goes to the AI with its text (`Composer.aiSeesImages`), as the panel's header says it.
    static func screenshotSent(_ text: ScreenText, language: String) -> String {
        let t = InterfaceWords(language: language)
        let lines = text.lineCount
        return lines == 0 ? t.tr("截图（没有文字）· 图片发给 AI", "Screenshot (no text) · its image goes to the AI")
            : t.tr("截图 · \(lines) 行 · 图片和认出的文字一起发给 AI", "Screenshot · \(lines) lines · its image and text go to the AI")
    }

    /// The header line for a follow-up's screenshot (`Composer.followUpAttachment`): being read, or ready.
    public static func followUpHeader(_ composer: Composer, language: String) -> [String] {
        let t = InterfaceWords(language: language)
        switch composer.followUpAttachment {
        case .screenshot(.recognizing)?: return [composer.messages.reply.reading]
        case let .screenshot(.ready(text))? where composer.sendsFollowUpImage: return [screenshotSent(text, language: language)]
        case let .screenshot(.ready(text))?:
            return [t.tr("截图 · \(text.lineCount) 行 · 只发送认出的文字", "Screenshot · \(text.lineCount) lines · only its text is sent")]
        case .copiedText?, .front?, nil: return []
        }
    }
}

