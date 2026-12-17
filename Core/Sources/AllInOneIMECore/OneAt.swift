import Foundation

/// One @ (0.7.0): the magic key, then whatever the user wants. The list says what can be done with the text, the likeliest
/// first, each row what ⏎ does with it: the commands its letters start (a power user's `@tr`), what is known at once
/// (a sum's value, a web address, an app or folder, a reminder for a time in it), else Ask AI (the `@question`
/// conversation, 0.7.8), the writing actions (Translate, Improve, the user's own AI instructions once used), and Ask AI
/// always, so that nothing is a dead end; where the window in front may go with it, Ask AI with what's in front right
/// after Ask AI (0.7.8, revision 10: `Composer+AskRows.swift`). Nothing is sent or run before ⏎; only the window in front
/// is read, on the device, for the row that would take it. The same on every platform: the sources are the session's
/// services (an app index, a reminder's reading of a time); where a platform has none, those rows don't appear.
public enum OneAt {
    /// What a row does with ⏎.
    public enum Action: Equatable, Sendable {
        /// A command found by its name (or its summary, title, keywords): picked as the command list picks it.
        case command(Command)
        /// A sum's value (`Arithmetic`): it goes in place of the text.
        case value(String)
        /// A web address, an app, a folder or a file: opened.
        case open(SearchResult)
        /// A time read from the text: the reminder, added.
        case reminder(ReminderDraft)
        /// A writing action on the text, or on the selection: what `@name text` does (`@improve`, `@translate`,
        /// `@question`, `@reply`, a prompt command, a plugin that takes text).
        case write(Command)
        /// The selection rewritten as the text typed says (`Command.edit`, what `@improve text` does on a selection).
        case edit
        /// Ask AI with what is in front: the text typed, and the window the field is in, read on the device as it is typed
        /// (`Composer+AskRows.swift`). Next to Ask AI's own row (`.write(.question)`), which sends only what was typed.
        case askFront

        /// What tells two rows apart while the list changes: a highlight stays on its row.
        public var id: String {
            switch self {
            case let .command(command): return "command:" + command.name
            case let .value(value): return "value:" + value
            case let .open(result): return "open:" + result.path
            case let .reminder(reminder): return "reminder:" + reminder.title
            case let .write(command): return "write:" + command.name
            case .edit: return "edit"
            case .askFront: return "askFront"
            }
        }

        /// The command whose use it counts for (`CommandUsage`), and whose name the row shows, dimmed.
        public var command: Command? {
            switch self {
            case let .command(command), let .write(command): return command
            case .value: return nil
            case .open: return .open
            case .reminder: return .reminder
            case .edit: return .improve
            case .askFront: return .question
            }
        }
    }

    /// Why a row listed can't be done where the text is typed (`Composer.oneAtUnavailable`): an AI command typed by its
    /// name in an app with No AI or in a password field; Ask AI with what's in front where nothing can be read. It is
    /// listed, so that its name still finds it (and the rows keep their places), dimmed with the reason; picking it only
    /// says why.
    public enum Unavailable: Equatable, Sendable {
        /// The app has No AI (Settings → Privacy's apps without AI).
        case noAI
        /// A password field: secure input on, or a field known as one.
        case passwordField
        /// Ask AI with what's in front, where nothing in the window could be read (`Composer.aheadUnreadable`).
        case frontUnreadable

        /// What its row says in place of what the command does.
        public func reason(_ t: InterfaceWords) -> String {
            switch self {
            case .noAI: return t.tr("这个 App 里不用 AI", "No AI in this app")
            case .passwordField: return t.tr("密码框里不用 AI", "No AI in a password field")
            case .frontUnreadable: return t.tr("读不到当前应用", "Can't read this app")
            }
        }
    }

    /// What the rows are worked out from.
    public struct Input {
        /// The text after the magic key, as it would be with the pinyin's first candidate.
        public var text: String
        /// The letters right after the key while they are a name being typed (English) or composed as pinyin: what
        /// command names and an app's pinyin or initials are looked up by. Nil: none.
        public var letters: String?
        /// The text selected in the field when the key was typed (nil: none).
        public var selection: String?
        /// The commands offered, and those whose name the letters start, in the order the command list has them
        /// (`Command.palette`).
        public var commands: [Command]
        public var named: [Command]
        public var usage: CommandUsage
        /// The app typed in (its bundle id), whether it is a chat app, whether it has No AI (`AppProfile.noAI`).
        public var app: String?
        public var chat: Bool
        public var noAI: Bool
        /// The first of the input languages.
        public var mainLanguage: Language
        /// What is known at once for a text (`SessionServices.instantResults`), and the files Spotlight found for this
        /// one so far.
        public var instant: (String) -> [SearchResult]
        public var files: [SearchResult]
        /// The reminder for a time in the text (`SessionServices.parseReminder`); nil: none there.
        public var reminder: (String) -> ReminderDraft?
        /// The words of the user's commands (summary, title, keywords), split and folded as `OneAt.words` does: what a
        /// text finds them by besides their names.
        public var words: (Command) -> [String]
        /// Whether Ask AI with what's in front is offered beside Ask AI (`Composer.offersAhead`), and whether the text
        /// points at what is in front (`FrontPointer`: that row first then).
        public var front = false
        public var pointed = false

        public init(text: String, letters: String? = nil, selection: String? = nil, commands: [Command], named: [Command] = [],
                    usage: CommandUsage = CommandUsage(), app: String? = nil, chat: Bool = false, noAI: Bool = false,
                    mainLanguage: Language = .chinese, instant: @escaping (String) -> [SearchResult] = { _ in [] },
                    files: [SearchResult] = [], reminder: @escaping (String) -> ReminderDraft? = { _ in nil },
                    words: @escaping (Command) -> [String] = { _ in [] }) {
            self.text = text
            self.letters = letters
            self.selection = selection
            self.commands = commands
            self.named = named
            self.usage = usage
            self.app = app
            self.chat = chat
            self.noAI = noAI
            self.mainLanguage = mainLanguage
            self.instant = instant
            self.files = files
            self.reminder = reminder
            self.words = words
        }
    }

    /// The most apps, folders and files listed for a text: what is known at once, and as many of Spotlight's files.
    public static let openLimit = 3
    /// The most of the user's own writing actions listed for a sentence or a selection.
    public static let ownLimit = 3

    /// `command` among `builtins`, the built-in writing actions offered (`actions`): a preset by what it is, whatever it
    /// is called now (`Config.presetCommands`); deleted, it isn't offered.
    static func builtin(_ command: Command, in builtins: ArraySlice<Command>) -> Command? {
        builtins.first { offered in command.preset.map { offered.preset == $0 } ?? (offered.name == command.name) }
    }

    /// The rows for `input`, in order ("The order, exactly"): 1 the commands the letters start (and the user's own found
    /// by their words), then the instant rules that apply, in this order: 2 a sum's value, 3 a web address, 4 an app,
    /// folder or file, 5 a reminder for a time. 6 Free text that none of these match (a question, a sentence, one in
    /// another language) has Ask AI first, the `@question` conversation (owner, 0.7.8), then the writing actions by use
    /// in this app (then overall; unused, Translate then Improve). 7 After a row of 1–5: Ask AI for a question, Translate
    /// for another language, the writing actions by use, Ask AI last. Ask AI with what's in front right after Ask AI where
    /// it is offered, both first where the text points at what is in front (`withAskFront`). With a selection and nothing
    /// typed: Reply first in a chat app, Translate or Improve by the selected text, the writing actions, Ask AI about it
    /// last; text typed with a selection is an instruction for it. AI rows aren't offered in an app with No AI, nor Reply
    /// outside chat apps, nor a command that is off.
    public static func actions(_ input: Input) -> [Action] {
        let text = input.text.trimmingCharacters(in: .whitespaces)
        let ai = !input.noAI
        // The built-in writing actions, where they are offered (not off): the catalog has them first.
        let builtins = input.commands.prefix { $0.custom == nil && $0.plugin == nil && $0.script == nil }
        func offered(_ command: Command) -> Command? { builtin(command, in: builtins) }
        var rows: [Action] = []
        var listed = Set<String>()
        func add(_ action: Action) { if listed.insert(action.id).inserted { rows.append(action) } }

        if let selection = input.selection {
            // Letters that start a command's name put it first here too.
            input.named.forEach { add(.command($0)) }
            if !text.isEmpty {
                // An instruction for the selection ("改正式一点"), then a reply that says it, then a question about it.
                // @edit doesn't depend on the presets (spec rule 4): offered whether or not @improve is.
                if ai { add(.edit) }
                if ai, input.chat, let reply = offered(.reply) { add(.write(reply)) }
                if ai, let question = offered(.question) { add(.write(question)) }
                return rows
            }
            if ai, input.chat, let reply = offered(.reply) { add(.write(reply)) }
            let other = isOtherLanguage(selection, main: input.mainLanguage)
            if ai, let first = offered(other ? .translate : .improve) { add(.write(first)) }
            writingActions(input, other: other).forEach { add(.write($0)) }
            if ai, let question = offered(.question) { add(.write(question)) }
            return rows
        }

        // Nothing typed: the command list, the most used (here first) on top; without AI here, the commands that don't
        // use it.
        guard !text.isEmpty || input.letters?.isEmpty == false else {
            let all = input.named.isEmpty ? Command.palette("", in: input.commands, usage: input.usage, app: input.app, limit: .max) : input.named
            return all.filter { ai || !$0.usesAI }.map(Action.command)
        }

        // 1. The commands the letters start, then the user's own found by their words.
        input.named.forEach { add(.command($0)) }
        for command in found(byWords: text, input) where ai || !command.usesAI { add(.command(command)) }
        var ruled = false
        // 2. A sum: its value.
        if let value = Arithmetic.value(of: text) {
            add(.value(Arithmetic.format(value)))
            ruled = true
        }
        // 3. A web address: opened in the browser.
        let web = SearchResult.web(text)
        if let web {
            add(.open(web))
            ruled = true
        }
        // 4. An app, a folder, a file opened before (what is known at once): by the letters (an app's pinyin or
        // initials), then by the text. Spotlight's files join below all the rows (`withFiles`).
        var instant: ArraySlice<SearchResult> = []
        if web == nil, Arithmetic.value(of: text) == nil {
            var known: [SearchResult] = []
            for query in [input.letters, text].compactMap({ $0 }) where !query.isEmpty {
                known += unlisted(input.instant(query), after: known)
            }
            instant = known.prefix(openLimit)
            instant.forEach { add(.open($0)) }
            if !instant.isEmpty { ruled = true }
        }
        // 5. A time: the reminder, the rest of the text its title.
        if let reminder = input.reminder(text), reminder.due != nil, !reminder.title.isEmpty {
            add(.reminder(reminder))
            ruled = true
        }
        let other = isOtherLanguage(text, main: input.mainLanguage)
        // 6. Free text, no command named and no instant rule above (a question, a sentence, another language): Ask AI
        // first, the conversation (`QuestionChat`), then Translate and Improve (owner, 0.7.8).
        let free = !ruled && input.named.isEmpty
        if free, ai, let ask = offered(.question) { add(.write(ask)) }
        // 7. After a command named or an instant row: a question, Ask AI; mostly another language than the main input
        // language, Translate.
        if !free, isQuestion(text), ai, let ask = offered(.question), !input.named.contains(ask) { add(.write(ask)) }
        if !free, other, ai, let translate = offered(.translate), !input.named.contains(translate) { add(.write(translate)) }
        // The writing actions by use (free text, or another language: Translate before Improve when neither was used),
        // then Ask AI last; not one whose command the letters named (its row is there).
        let named = Set(input.named.map(\.name))
        writingActions(input, other: other || free).filter { !named.contains($0.name) }.forEach { add(.write($0)) }
        if ai, let ask = offered(.question), !named.contains(ask.name) { add(.write(ask)) }
        let files = unlisted(input.files, after: Array(instant)).prefix(openLimit)
        return withAskFront(withFiles(rows, files.map(Action.open)), front: input.front, pointed: input.pointed)
    }

    /// `results` without what `listed` has, each once: one row per app, its copies (an old build, a second install: the
    /// same `bundleID` and name, as the platform told them; nothing read here, on the key) one, as the same path is. Two
    /// apps with one bundle ID but their own names (Xcode, Xcode-beta) keep a row each.
    static func unlisted(_ results: [SearchResult], after listed: [SearchResult]) -> [SearchResult] {
        func same(_ a: SearchResult, _ b: SearchResult) -> Bool { a.path == b.path || a.bundleID != nil && a.bundleID == b.bundleID && a.name == b.name }
        var kept: [SearchResult] = []
        for result in results where !(listed + kept).contains(where: { same($0, result) }) { kept.append(result) }
        return kept
    }

    /// `rows` with Ask AI with what's in front where it is offered (`front`): right after Ask AI, wherever that is (0.7.8,
    /// revision 10); where the text points at what is in front (`pointed`), the two first, that one leading. None where
    /// Ask AI isn't listed (No AI, its name typed).
    static func withAskFront(_ rows: [Action], front: Bool, pointed: Bool) -> [Action] {
        guard front, let ask = rows.firstIndex(of: .write(.question)) else { return rows }
        var rows = rows
        guard pointed else {
            rows.insert(.askFront, at: ask + 1)
            return rows
        }
        rows.remove(at: ask)
        return [.askFront, .write(.question)] + rows
    }

    /// Ask AI's two rows, in their order: Ask AI, then with what's in front; where the text points at what is in front
    /// (`pointed`), the other way round.
    static func askRows(pointed: Bool) -> [Action] {
        pointed ? [.askFront, .write(.question)] : [.write(.question), .askFront]
    }

    /// `rows` with Spotlight's files: they come after the rows are shown, so they never take the first row nor move the
    /// highlight (⏎ does the same whether Spotlight answered yet or not): below the rows, above Ask AI when it is the
    /// last (and above Ask AI with what's in front, which `withAskFront` puts after it); none where there is no row of
    /// the rules (nothing to keep first).
    static func withFiles(_ rows: [Action], _ files: [Action]) -> [Action] {
        let files = files.filter { !rows.contains($0) }
        guard !rows.isEmpty, !files.isEmpty else { return rows }
        let ask = rows.count > 1 && rows.last == .write(.question) ? 1 : 0
        return Array(rows.dropLast(ask)) + files + rows.suffix(ask)
    }

    /// Improve and Translate, and the user's own writing actions once used (at most `ownLimit`: the most used in this app,
    /// then overall), by use in this app, then overall; ties in the order the text gives (Translate first for another
    /// language, else Improve), the user's after them in the catalog's. Without AI here, none (each is the AI's).
    static func writingActions(_ input: Input, other: Bool) -> [Command] {
        let builtins = Set(input.commands.prefix { $0.custom == nil && $0.plugin == nil && $0.script == nil }.map(\.name))
        var actions: [Command] = []
        if !input.noAI {
            let presets: [PresetCommand] = other ? [.translate, .improve] : [.improve, .translate]
            actions += presets.compactMap { preset in input.commands.first { $0.preset == preset && builtins.contains($0.name) } }
        }
        // The user's own used anywhere, the most used in this app first, then overall, then in the catalog's order.
        let own = input.commands.enumerated().filter { _, command in
            takesText(command) && (!input.noAI || !command.usesAI) && input.usage.score(command.name) > 0
        }.map { offset, command in
            (command, here: input.usage.score(command.name, in: input.app), all: input.usage.score(command.name), offset)
        }.sorted { a, b in
            if a.here != b.here { return a.here > b.here }
            if a.all != b.all { return a.all > b.all }
            return a.3 < b.3
        }.prefix(ownLimit).map(\.0)
        actions += own
        let order = Dictionary(actions.enumerated().map { ($0.element.name, $0.offset) }, uniquingKeysWith: { first, _ in first })
        return actions.sorted { a, b in
            let (inA, inB) = (input.usage.score(a.name, in: input.app), input.usage.score(b.name, in: input.app))
            if inA != inB { return inA > inB }
            let (allA, allB) = (input.usage.score(a.name), input.usage.score(b.name))
            if allA != allB { return allA > allB }
            return order[a.name]! < order[b.name]!
        }
    }

    /// Whether `command` is one of the user's own writing actions: a prompt command (an AI instruction), a prompt plugin
    /// (one that sends the text to the AI with its instruction). Never a `run`, `terminal` or `link` command, a script or
    /// link plugin, a snippet or a script extension: those are offered only by what the text says of them
    /// (`found(byWords:)`).
    static func takesText(_ command: Command) -> Bool {
        if let plugin = command.plugin { return plugin.manifest.type == .prompt }
        return command.custom?.type == .prompt && command.script == nil
    }

    /// The user's own commands (custom ones, plugins, script extensions, snippets) whose words (`Input.words`: summary,
    /// title, keywords) each word of `text` starts, in any language (Chinese anywhere in them: "签名" in "邮件签名"), in the
    /// catalog's order. Not the built-in ones: those are found by name.
    static func found(byWords text: String, _ input: Input) -> [Command] {
        let keywords = text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !keywords.isEmpty, text.count <= 60 else { return [] }
        let named = Set(input.named.map(\.name))
        return input.commands.filter { command in
            guard command.custom != nil || command.plugin != nil || command.script != nil, !named.contains(command.name) else { return false }
            let words = input.words(command)
            return !words.isEmpty && keywords.allSatisfy { keyword in
                keyword.containsHan ? words.contains { $0.contains(keyword) } : words.contains { $0.hasPrefix(keyword) }
            }
        }
    }

    /// `text`'s words, lowercased and without accents: split where there is neither a letter nor a digit.
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !($0.isLetter || $0.isNumber) }.map(String.init)
    }

    // MARK: - What the text is

    /// The Chinese that makes a sentence a question.
    static let chineseQuestionWords = ["吗", "呢", "什么", "怎么", "为什么", "哪", "几", "多少"]
    /// The same words where they ask nothing: 几乎 (almost), 过几天 (in a few days: 过几 with a time, not 去过几次), 没什么
    /// (it's nothing), 怎么都 (any way will do), 哪怕 (even if), 多少有点 (somewhat) …: taken out before the words above are
    /// looked for.
    static let chineseNonQuestions = ["几乎", "好几", "这几", "那几", "前几", "后几", "十几", "几十", "几百", "几千", "几万",
                                      "没什么", "没有什么", "不算什么", "什么都", "什么也", "不怎么", "怎么都", "怎么也",
                                      "哪怕", "哪里哪里", "哪儿都", "哪里都", "哪都", "多少有", "或多或少"]
    /// 过几天, 过几个月 …: "in a few days" where 过 starts the clause or follows an adverb, a particle or someone (过几天再说,
    /// 等过几天, 没过几天, 不过几天, 又过几天, 刚过几天, 经过几天, 我们过几天见); after a verb 过 says it happened and 几 asks
    /// how many (你学过几年中文, 你在北京住过几个月).
    static let inAFewTimes = try? NSRegularExpression(
        pattern: "(^|[\\s\\p{P}\\p{N}没不又刚已都还才再等就要会也只先经便我你他她它们咱这那])过几(个?(小时|星期|月)|[天日分秒周年])")

    /// The English words a question starts with.
    static let englishQuestionWords: Set<String> = ["how", "what", "why", "when", "where", "who", "whose", "whom", "which",
                                                     "can", "could", "should", "would", "will", "is", "are", "was", "were",
                                                     "do", "does", "did"]

    /// Whether `text` is a question: it ends with "?" or "？"; has 吗 呢 什么 怎么 为什么 哪 几 多少 in it where they ask
    /// (not 几乎, 没什么, 哪怕 …: `chineseNonQuestions`); or starts with how, what, why, … is, are, do, did (`what's`,
    /// `isn't`, `don't` too), but not "what a …".
    public static func isQuestion(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespaces)
        if text.hasSuffix("?") || text.hasSuffix("？") { return true }
        // 为什么 always asks, also before 都 or 也 (为什么都不来).
        var asking = chineseNonQuestions.reduce(text.replacingOccurrences(of: "为什么", with: "吗")) {
            $0.replacingOccurrences(of: $1, with: "，")
        }
        if let inAFewTimes {
            asking = inAFewTimes.stringByReplacingMatches(in: asking, range: NSRange(asking.startIndex..., in: asking), withTemplate: "$1，")
        }
        if chineseQuestionWords.contains(where: { asking.contains($0) }) { return true }
        let words = text.lowercased().replacingOccurrences(of: "’", with: "'").split(whereSeparator: \.isWhitespace)
        guard var first = words.first.map(String.init) else { return false }
        // "what a lovely day" exclaims; "what's a good way …" asks: only the uncontracted "what".
        if first == "what", words.count > 1, ["a", "an"].contains(words[1]) { return false }
        if first.hasSuffix("n't") { first = first == "can't" ? "can" : first == "won't" ? "will" : String(first.dropLast(3)) }
        first = String(first.prefix { $0.isLetter })  // what's → what
        return englishQuestionWords.contains(first)
    }

    /// The language most of `text` is in: Chinese by its Han characters, else by `Language.of`, a Latin word counting as
    /// two characters (a Chinese sentence with an English name in it is Chinese).
    public static func mostly(_ text: String) -> Language {
        var han = 0, latinWords = 0, inWord = false
        for character in text {
            if String(character).containsHan {
                han += 1
                inWord = false
            } else if character.isLetter {
                if !inWord { latinWords += 1 }
                inWord = true
            } else {
                inWord = false
            }
        }
        if han > 0, han >= 2 * latinWords { return .chinese }
        let rest = String(String.UnicodeScalarView(text.unicodeScalars.filter { !String($0).containsHan }))
        return Language.of(rest)
    }

    /// Whether `text` is mostly in another language than `main` (letters only: a sum or an address has none).
    /// Japanese (`Language.isJapanese`) is never an input language: always another.
    static func isOtherLanguage(_ text: String, main: Language) -> Bool {
        guard text.contains(where: \.isLetter) else { return false }
        return Language.isJapanese(text) || mostly(text) != main
    }
}

/// Arithmetic for one @: a small evaluator of numbers and `+ - * / × ÷ ( ) % ^ .` only (their full-width forms too, as
/// pinyin types them: "。" a point, "……" a power), never a script engine on the text. `%` after a number is percent
/// ("200*15%" is 30), `^` a power, right to left. All of the text must be a sum with at least one operator ("3" alone is
/// no sum), and not, as a whole, a date or a phone number ("2026-11-06", "010-12345678": `isDateOrPhoneNumber`, one rule
/// on every platform).
public enum Arithmetic {
    /// The value of `text`, or nil when it isn't all a sum (a letter, an unknown sign, unbalanced brackets, a division by
    /// zero, a value too large), or all of it is one date or phone number (`isDateOrPhoneNumber`).
    public static func value(of text: String) -> Double? {
        let normalized = text.replacingOccurrences(of: "……", with: "^").unicodeScalars.map { scalar -> Character in
            // Full-width ASCII (＋－＊／（）％＾．０–９), as pinyin may type them.
            if (0xFF01...0xFF5E).contains(scalar.value), let ascii = Unicode.Scalar(scalar.value - 0xFEE0) { return Character(ascii) }
            switch scalar {
            case "×": return "*"
            case "÷": return "/"
            case "−": return "-"
            case "。": return "."
            default: return Character(scalar)
            }
        }
        guard normalized.count <= 200, normalized.contains(where: \.isNumber) else { return nil }
        var parser = Parser(characters: normalized.filter { !$0.isWhitespace })
        guard let value = parser.sum(), parser.atEnd, parser.operators > 0, value.isFinite,
              !isDateOrPhoneNumber(String(normalized)) else { return nil }
        return value
    }

    /// Whether all of `text` (its digits ASCII) is one date or one phone number as they are written, by the same rule on
    /// every platform. A date: three numbers with the same "-", "/" or "." between them, a year of four digits first or
    /// last, and a month and a day that can be ("2026-11-06", "2026/11/06", "11/06/2026", "2026.11.06"). A phone number:
    /// groups of digits split by "-" or spaces, 7 to 15 digits in all, either after a "+" ("+86 138 0013 8000"), or two
    /// groups or more, the last of 4 digits or more and the first of 3 or starting with 0 ("010-12345678", "555-1234",
    /// "138-0013-8000"). Two numbers ("7/2", "3/4", "11/5", "100-20", "12-3") are neither: a sum.
    static func isDateOrPhoneNumber(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespaces)
        return isDate(text) || isPhoneNumber(text)
    }

    private static func isDigits(_ part: Substring) -> Bool { !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber } }

    private static func isDate(_ text: String) -> Bool {
        func month(_ part: Substring) -> Bool { part.count <= 2 && Int(part).map { (1...12).contains($0) } == true }
        func day(_ part: Substring) -> Bool { part.count <= 2 && Int(part).map { (1...31).contains($0) } == true }
        for separator: Character in ["-", "/", "."] {
            let parts = text.split(separator: separator, omittingEmptySubsequences: false)
            guard parts.count == 3, parts.allSatisfy(isDigits) else { continue }
            let (a, b, c) = (parts[0], parts[1], parts[2])
            if a.count == 4, month(b), day(c) { return true }
            if c.count == 4, month(a) && day(b) || day(a) && month(b) { return true }
        }
        return false
    }

    private static func isPhoneNumber(_ text: String) -> Bool {
        let international = text.hasPrefix("+")
        let rest = international ? text.dropFirst() : Substring(text)
        guard rest.allSatisfy({ $0.isASCII && $0.isNumber || $0 == "-" || $0 == " " }) else { return false }
        let groups = rest.split(omittingEmptySubsequences: false) { $0 == "-" || $0 == " " }
        guard groups.allSatisfy(isDigits), (7...15).contains(groups.reduce(0) { $0 + $1.count }) else { return false }
        if international { return true }
        guard groups.count >= 2, let first = groups.first, let last = groups.last, last.count >= 4 else { return false }
        return first.hasPrefix("0") || first.count == 3
    }

    /// `value` as it goes in: an integer without a point ("23"), else up to 12 significant digits, no trailing zeros
    /// ("3.5", "0.3").
    public static func format(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        var text = String(format: "%.12g", value)
        if text.contains("."), !text.contains("e") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }

    /// A recursive-descent parser: sum = product (("+" | "-") product)*; product = power (("*" | "/") power)*;
    /// power = unary ("^" power)?; unary = "-" unary | "+" unary | postfix; postfix = atom "%"*; atom = number | "(" sum ")".
    private struct Parser {
        let characters: [Character]
        var at = 0
        /// How many operators were read: a sum has one at least.
        var operators = 0

        init(characters: [Character]) { self.characters = characters }

        var atEnd: Bool { at == characters.count }
        private var next: Character? { at < characters.count ? characters[at] : nil }

        mutating func sum() -> Double? {
            guard var value = product() else { return nil }
            while let sign = next, sign == "+" || sign == "-" {
                at += 1
                operators += 1
                guard let right = product() else { return nil }
                value = sign == "+" ? value + right : value - right
            }
            return value
        }

        mutating func product() -> Double? {
            guard var value = power() else { return nil }
            while let sign = next, sign == "*" || sign == "/" {
                at += 1
                operators += 1
                guard let right = power() else { return nil }
                if sign == "/" {
                    guard right != 0 else { return nil }
                    value /= right
                } else {
                    value *= right
                }
            }
            return value
        }

        mutating func power() -> Double? {
            guard let base = unary() else { return nil }
            guard next == "^" else { return base }
            at += 1
            operators += 1
            guard let exponent = power(), abs(exponent) <= 1000 else { return nil }
            return pow(base, exponent)
        }

        mutating func unary() -> Double? {
            if next == "-" || next == "+" {
                let negative = next == "-"
                at += 1
                return unary().map { negative ? -$0 : $0 }
            }
            guard var value = atom() else { return nil }
            while next == "%" {
                at += 1
                operators += 1
                value /= 100
            }
            return value
        }

        mutating func atom() -> Double? {
            if next == "(" {
                at += 1
                guard let value = sum(), next == ")" else { return nil }
                at += 1
                return value
            }
            var digits = ""
            while let c = next, c.isASCII, c.isNumber || c == "." {
                digits.append(c)
                at += 1
            }
            // "1.2.3", "." alone: no number.
            guard !digits.isEmpty, digits.filter({ $0 == "." }).count <= 1, digits != "." else { return nil }
            return Double(digits)
        }
    }
}
