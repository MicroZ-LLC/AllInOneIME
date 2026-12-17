import Foundation

/// The candidate panel as data, the same on every platform: what `PanelPresenter` makes of the composer, and what each
/// shell draws (the Mac: `CandidateView`). From top to bottom: Translate as You Type's chip, where a conversation can go
/// on (`handoff`), the input line, the header's lines, the rows, the status, and the footer with the detail on its right;
/// the pinyin candidates shown with the rows (`candidates`) on the side nearest the caret. Its text is in the language
/// and with the key names it was made with; what is structure (a caret, a list of choices, lines) is data, for each
/// shell to draw its own way.
public struct PanelModel: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        /// How a row is drawn.
        public enum Kind: Equatable, Sendable {
            /// Level-one pinyin candidate (and a list's row).
            case candidate
            /// The sentence as typed (level two, row 0); dimmed. Dimmed the same way, rows nothing picks: a list's
            /// information, one @'s AI command where AI isn't used.
            case original
            /// A version or rewrite from the model (level two).
            case translation
        }

        /// Its number ("1"), or "" (a row nothing picks by number), or a mark ("✓", "›"), or the key that picks it (a
        /// message to send, an issue to open: ⏎, "Enter").
        public var label: String
        public var text: String
        /// Smaller, after the text: the language, the style, where a file is …
        public var comment: String
        public var kind: Kind
        /// False while it's still coming in (a caret after it).
        public var isComplete: Bool
        /// A symbol in a colored rounded square before the text, like the icons of iOS Settings.
        public var icon: IconToken?
        /// A click picks it and the pointer over it highlights it; not a line a script printed or a list's information,
        /// which nothing picks.
        public var pickable: Bool
        /// What a click on it picks: the index `Composer.pickClicked` takes, which the session finds here for the row
        /// a shell says was clicked (`SessionEvent.pick`). The row's own index, but in a conversation, whose rows are its
        /// questions and answers, an answer's or a version's place among what it picks (`QuestionChat.picks`), and nil for
        /// a question or an answer that offered versions; nil for one @'s row that isn't `pickable`.
        public var choice: Int?
        /// Nothing picks it, but a click on it says why, as ⏎ on it does (`SessionEvent.pick`): one @'s AI command where
        /// AI isn't used (`Composer.oneAtUnavailable`). The pointer over it doesn't highlight it
        /// (`CandidateLayout.row(at:frames:rows:clicked:)`).
        public var saysWhy: Bool

        // What follows only says how the row looks: a shell may draw the row without it, from what is above.

        /// What picking it does, in a word or two of the interface language ("打开", "上屏", "保留原文"): one @'s rows, said
        /// on the highlighted one, and the sentence as typed (row 0), said beside it. Nil: not said.
        public var action: String?
        /// The start of `comment` as a tag of its own: a rewrite's style ("润色"), a translation's language. Nil: none.
        public var tag: Tag?
        /// Whether `comment` only describes what the row does (a built-in command's summary in the one @ list): a shell
        /// that keeps those rows short may leave it out.
        public var commentDescribes: Bool
        /// Smaller, before the text: what an arithmetic result answers ("23*17", its text "= 391"). Nil: none.
        public var lead: String?
        /// The end of `comment` on a line of its own, under the text (`@stats`'s row: where the week's commands came
        /// from). A shell that draws it leaves it out of the comment after the text. Nil: none.
        public var secondLine: String?
        /// What the row is in an `@question` conversation drawn as a chat (`PanelModel.chat`): what the user asked (under
        /// the round's name), the AI's answer, a version to insert. Nil: an ordinary row.
        public var chatLine: ChatLine?
        /// Drawn on one line, cut short with "…", and quieter: an earlier round's version in a conversation (its
        /// `kind` is `.original`, dimmed, as is everything of the earlier rounds).
        public var compact: Bool
        /// The whole text the row is the start of (a clipboard history text's: its row shows only its first line, cut
        /// short), for a shell that shows more of it beside the panel (`ClipboardTextPreview`; the Mac's text preview).
        /// Nil: the row is all there is to see (an image's row, any other list's).
        public var fullText: String?

        /// A tag on a row: its text, and what it is for a shell that tints it (a rewrite style's `RewriteStyle.tag`:
        /// "POLISH", "CONCISE", "FORMAL" …; "": none, neutral).
        public struct Tag: Equatable, Sendable {
            public var text: String
            public var tint: String

            public init(text: String, tint: String = "") {
                self.text = text
                self.tint = tint
            }
        }

        public init(label: String, text: String, comment: String = "", kind: Kind, isComplete: Bool = true,
                    icon: IconToken? = nil, pickable: Bool = true, choice: Int? = nil, action: String? = nil, tag: Tag? = nil,
                    commentDescribes: Bool = false, lead: String? = nil, secondLine: String? = nil, saysWhy: Bool = false,
                    chatLine: ChatLine? = nil, compact: Bool = false, fullText: String? = nil) {
            self.label = label
            self.text = text
            self.comment = comment
            self.kind = kind
            self.isComplete = isComplete
            self.icon = icon
            self.pickable = pickable
            self.choice = choice
            self.action = action
            self.tag = tag
            self.commentDescribes = commentDescribes
            self.lead = lead
            self.secondLine = secondLine
            self.saysWhy = saysWhy
            self.chatLine = chatLine
            self.compact = compact
            self.fullText = fullText
        }
    }

    /// A key and what it does ("⏎" "上屏"), as a shell draws the footer: the key on a keycap, the words after it.
    public struct Hint: Equatable, Sendable {
        public var key: String
        public var text: String

        public init(_ key: String, _ text: String) {
            self.key = key
            self.text = text
        }
    }

    /// The line under the rows.
    public enum Status: Equatable, Sendable {
        case none
        /// Waiting for something (dimmed).
        case loading(String)
        case hint(String)
        /// A hint with a list under it, an item a line (what an issue report fills in besides its title).
        case list(String, items: [String])
        /// Drawn in red, after "⚠︎". A message from elsewhere (a script's error, a server's) may have line breaks.
        case error(String)
    }

    /// A mark before the status's text (`statusIcon`), by what it stands for, as `IconToken.Builtin` names the rows'
    /// icons: each shell draws its own, the size of the text (the Mac: `VoiceBarsView`). Voice input's is sound bars, no
    /// microphone; its two states told apart by more than their color.
    public enum StatusIcon: String, CaseIterable, Sendable {
        /// Voice input recording (the voice key held): the bars in red, moving.
        case listening
        /// The voice key let go, its final text awaited: the bars dimmed, low and still.
        case recognizing
    }

    /// The line of input on top, with its caret: what is being typed (nothing is marked in the field: pinyin, a command's
    /// draft), a refine instruction or an `@question` conversation's next question being typed.
    public struct Input: Equatable, Sendable {
        /// What it is, before the text: "refine › ", "question 2/5 › " (empty: the text says it, "improve › …").
        public var prompt: String
        public var text: String
        /// Where the caret is in `text`, in characters (`Character`, 0 … text.count); nil: none, the text only shown (a
        /// command sent).
        public var caret: Int?
        /// What is selected of `text`, in characters, drawn highlighted (a conversation's line: `Composer.refineSelection`;
        /// the caret is at one of its ends). Nil: nothing.
        public var selection: Range<Int>?

        public init(prompt: String = "", text: String, caret: Int?, selection: Range<Int>? = nil) {
            self.prompt = prompt
            self.text = text
            self.caret = caret
            self.selection = selection
        }
    }

    /// Where an `@question` conversation can go on (⌘⏎): a title, and the destinations, each
    /// with the shortcut that picks it ("⌥1", "Alt+1").
    public struct Handoff: Equatable, Sendable {
        public struct Choice: Equatable, Sendable {
            public var shortcut: String
            public var name: String

            public init(shortcut: String, name: String) {
                self.shortcut = shortcut
                self.name = name
            }
        }

        public var title: String
        public var choices: [Choice]

        public init(title: String, choices: [Choice]) {
            self.title = title
            self.choices = choices
        }
    }

    /// Translate as You Type's chip (「中 → 英」): the language typed and the one it translates into, each a part to click.
    public struct Chip: Equatable, Sendable {
        public var source: String
        public var target: String

        public init(source: String, target: String) {
            self.source = source
            self.target = target
        }

        /// As the panel draws it in the interface language `language`: 「中 → 英」 in Chinese (「中 → 韓」 in Traditional
        /// Chinese), the language codes ("ZH → EN") in the others.
        public init(_ chip: TranslateMode.Chip, language: String) {
            let t = InterfaceWords(language: language)
            if t.chinese {
                self.init(source: t.chineseOnly(chip.sourceText), target: t.chineseOnly(chip.targetText))
            } else {
                self.init(source: chip.sourceTag, target: chip.targetTag)
            }
        }
    }

    /// A part of the chip, clicked.
    public enum ChipPart: Equatable, Sendable {
        case source, target
    }

    public var rows: [Row]
    /// The row the key that picks takes (⏎, Space; Tab too on suggestions' rows): drawn selected.
    public var highlighted: Int?
    public var status: Status
    /// A mark before the status's text (voice input's), drawn instead of any character in it. Nil: none.
    public var statusIcon: StatusIcon?
    /// The line of input with its caret, first (or after `handoff`).
    public var input: Input?
    /// Where a conversation can go on, on top.
    public var handoff: Handoff?
    /// The lines above the rows, each its own: what the panel works on (the text selected in the field), what the draft
    /// has attached (a screenshot's two), the refinements so far.
    public var header: [String]
    /// The pinyin candidates on one line ("1 你好   2 拟好 …"), while they are composed with rows that aren't them (one @'s
    /// after the magic key; results, or a conversation, a follow-up is typed after), on the side of the panel nearest the
    /// caret, the rows on the far side: the word is picked first, then what to do with it. Below the caret, at the top, under the input line; above it, under the rows and the
    /// status, just above the footer. The header (a selection's line) stays just above the rows either way. Nil: none
    /// (plain typing's candidates are the rows).
    public var candidates: String?
    /// The candidate of `candidates` highlighted, by its place on the line (what Space picks; ← → move it).
    public var candidatesHighlighted: Int
    public var footer: String
    /// On the footer's right: the page, the time a result took, a notice.
    public var detail: String?
    /// The footer as a few keys, for a shell that draws them as keycaps (the Mac): the two or three that matter here, and
    /// before them a line of what is going on (`note`: "Claude Haiku 4.5 在写…"), the detail on the right as with `footer`.
    /// Empty and nil: `footerHints`, from `footer`. `footer` still says it all.
    public var hints: [Hint]
    public var note: String?
    /// What Space does with the pinyin candidates' line ("空格" "选词"), said at its end. Nil: not said.
    public var candidatesHint: Hint?
    /// How many more rows are on their way (an AI's versions not in yet): a shell may hold their places. 0: none.
    public var pending: Int
    /// What is awaited comes as numbered rows (an AI's versions, `@reply`'s replies): while none are in, a shell lays the
    /// panel out where they will start (the Mac keeps its left edge as they land). False: unnumbered or not known.
    public var numberedRowsComing = false
    /// The rows side by side, as macOS's own panel (`Config.candidateLayout`): the engine's candidates only.
    public var horizontal: Bool
    /// The rows are a conversation (`@question`): the panel is no taller than about half the screen, the rows scrolled
    /// to show the last one (or the highlighted one, when it's above).
    public var transcript: Bool
    /// The conversation drawn as a chat (0.7.8, with `transcript`): its header, the line of input at the bottom, the
    /// panel sized to the current round with the earlier ones above it (`Chat`). Nil: not a conversation.
    public var chat: Chat?
    /// Translate as You Type's chip on top; with it the panel is only as wide as it needs, unless a footer is there.
    public var chip: Chip?

    public init(rows: [Row] = [], highlighted: Int? = nil, status: Status = .none, statusIcon: StatusIcon? = nil, input: Input? = nil,
                handoff: Handoff? = nil, header: [String] = [], candidates: String? = nil, footer: String = "", detail: String? = nil,
                horizontal: Bool = false, transcript: Bool = false, chip: Chip? = nil, hints: [Hint] = [], note: String? = nil,
                candidatesHint: Hint? = nil, pending: Int = 0, candidatesHighlighted: Int = 0) {
        self.rows = rows
        self.highlighted = highlighted
        self.status = status
        self.statusIcon = statusIcon
        self.input = input
        self.handoff = handoff
        self.header = header
        self.candidates = candidates
        self.candidatesHighlighted = candidatesHighlighted
        self.footer = footer
        self.detail = detail
        self.horizontal = horizontal
        self.transcript = transcript
        self.chip = chip
        self.hints = hints
        self.note = note
        self.candidatesHint = candidatesHint
        self.pending = pending
    }

    /// A short notice on its own ("英", "已复制" …): the panel when there's nothing else to show.
    public static func notice(_ text: String) -> PanelModel { PanelModel(status: .hint(text)) }
}

// MARK: - The footer as keys

extension PanelModel {
    /// The footer as a shell draws it with keycaps: `hints` and `note` where the presenter chose them, else read from
    /// `footer`'s text: each of its parts (between " · ") that starts with a key, as that key ("⏎" for "空格 / ⏎ 上屏", "← →"
    /// for "← → 翻页", Esc for "→ 或 Esc 隐藏") and the words after it; a part without one as its words (key ""), the first,
    /// when it says something is going on ("生成中…"), as the note, unless the status says so already (`.loading`, as "AI 回答中…": the waiting is
    /// said once, where the answer comes; owner, 0.7.8). Left out: ↑↓ and digits (every list moves and picks so), and Esc
    /// only where three other keys fill the footer (it always backs out; with room it is said, in every panel alike: owner,
    /// 0.7.8), before words without a key ("打字筛选"); three at most. None: the footer is only words, drawn as they are.
    public var footerHints: (note: String?, hints: [Hint]) {
        if !hints.isEmpty || note != nil { return (note, hints) }
        var note: String?
        let waiting = isWaiting
        var parts: [(hint: Hint, escape: Bool)] = []
        for (index, part) in footer.components(separatedBy: " · ").enumerated() {
            let words = part.split(separator: " ", omittingEmptySubsequences: true)
            guard let first = words.first else { continue }
            guard Self.isKey(first) else {
                if index == 0, part.hasSuffix("…") { note = waiting ? nil : part } else { parts.append((Hint("", part), false)) }
                continue
            }
            // The keys at its start ("空格 / ⏎", "Tab 或 ⏎", "→ or Esc"): the action key's if there, else the first. "← →"
            // (a list's page turned) is one.
            var keys = [first], rest = words.dropFirst()
            if first == "←", rest.first == "→" {
                keys = ["← →"]
                rest = rest.dropFirst()
            }
            while rest.count >= 2, ["/", "或", "or"].contains(rest[rest.startIndex]), Self.isKey(rest[rest.startIndex + 1]) {
                keys.append(rest[rest.startIndex + 1])
                rest = rest.dropFirst(2)
            }
            guard !keys.contains(where: { $0.contains("↑") || $0.contains("↓") || $0.allSatisfy { $0.isNumber || $0 == "–" || $0 == "-" } })
            else { continue }
            // "→ 或 Esc 隐藏" (clipboard history on one page) as Esc, as on more pages ("Esc 隐藏"): one key for hiding.
            let key = keys.first { ["⏎", "↩", "Enter", "Return"].contains($0) } ?? (keys.contains("Esc") ? "Esc" : keys[0])
            parts.append((Hint(String(key), rest.joined(separator: " ")), key == "Esc"))
        }
        guard parts.contains(where: { !$0.hint.key.isEmpty }) else { return (nil, []) }
        if parts.filter({ !$0.escape && !$0.hint.key.isEmpty }).count >= 3 { parts.removeAll { $0.escape } }
        // Esc kept in the three: words without a key give it their place, the last first (clipboard history's).
        while parts.count > 3, parts.contains(where: \.escape), let words = parts.lastIndex(where: { $0.hint.key.isEmpty }) {
            parts.remove(at: words)
        }
        return (note, parts.prefix(3).map(\.hint))
    }

    /// `hints` a presenter chose, with Esc and what it does where they leave it out and have room (fewer than three):
    /// the words the footer gives it ("Esc 清除"), as every footer with room says Esc (owner, 0.7.8; the one @ list and
    /// the typed question). As they are where the footer says nothing of Esc.
    func withEscape(_ hints: [Hint]) -> [Hint] {
        guard !hints.isEmpty, hints.count < 3, !hints.contains(where: { $0.key == "Esc" }),
              let part = footer.components(separatedBy: " · ").first(where: { $0.hasPrefix("Esc ") }) else { return hints }
        return hints + [Hint("Esc", String(part.dropFirst(4)))]
    }

    /// The footer as a screen reader reads it: without its first part where that says what is going on ("回答中…") while
    /// the status says so already (`.loading`): the waiting is said once, as `footerHints` draws it once. Empty: nothing.
    public var spokenFooter: String {
        guard isWaiting else { return footer }
        let parts = footer.components(separatedBy: " · ")
        guard let first = parts.first, first.hasSuffix("…"), let leading = first.split(separator: " ").first,
              !Self.isKey(leading) else { return footer }
        return parts.dropFirst().joined(separator: " · ")
    }

    /// The keys' names in English and Simplified Chinese, as the code writes them; their names in the other interface
    /// languages are the catalog's translations of these (`translatedKeyNames`, generated from it by `make strings`).
    static let keyNames: Set<Substring> = ["Esc", "Tab", "Enter", "Return", "Space", "空格", "Backspace", "Delete", "Del"]

    /// Whether a word of the footer names a key: a key's symbol (⏎, ⌘C, ⇧⏎, →, ↑↓ …), its name (Esc, Tab, 空格, and the
    /// interface languages' names for them: Espace, スペース …), a shortcut written out (Ctrl+C), or a digit or range of
    /// them (0, 1–9).
    static func isKey(_ word: Substring) -> Bool {
        guard let first = word.unicodeScalars.first else { return false }
        if "⌘⌥⇧⌃⏎↩⌫⌦⇥⎋→←↑↓".unicodeScalars.contains(first) { return true }
        if keyNames.contains(word) || translatedKeyNames.contains(word) { return true }
        if let plus = word.firstIndex(of: "+"), ["Ctrl", "Shift", "Alt", "Win"].contains(word[..<plus]) { return true }
        return word.first?.isNumber == true && word.allSatisfy { $0.isNumber || $0 == "–" || $0 == "-" }
    }
}

// MARK: - A click on the line of input

extension PanelModel.Input {
    /// The line as a shell draws it (`PanelModel.inputLine`): its prompt and its text, "▏" at its caret.
    public var line: String {
        prompt + (caret.map { String(text.prefix($0)) + "▏" + String(text.dropFirst($0)) } ?? text)
    }

    /// The boundary between `text`'s characters nearest `offset`, a place between the characters of the line as drawn
    /// (`line`), in UTF-16 code units: where the shell's own text layout puts a click on it, on whichever of its lines
    /// it wraps onto. In the prompt or before it, the text's start (0); on either side of the caret drawn, its place;
    /// past the text, its end (`text.count`). Where a click on the line places the caret (`SessionEvent.placeCaret`).
    /// Counted in UTF-16, not characters: a text that starts with a combining mark (U+0301, U+FE0F) makes one character
    /// with the prompt's last space, but its code units still add up.
    public func boundary(atDrawn offset: Int) -> Int {
        let mark = "▏".utf16.count, widths = text.map(\.utf16.count)
        var left = prompt.utf16.count  // where boundary `k` is drawn: the caret drawn there is right of it
        var nearest = (boundary: 0, distance: Int.max)
        for k in 0...widths.count {
            if k > 0 { left += (caret == k - 1 ? mark : 0) + widths[k - 1] }
            let right = left + (caret == k ? mark : 0)
            let distance = offset < left ? left - offset : max(offset - right, 0)
            if distance < nearest.distance { nearest = (k, distance) }
        }
        return nearest.boundary
    }
}

// MARK: - Keys on the panel

extension PanelModel {
    /// The panel without its keys explained (`Config.keyHints` off): no footer keys, nor what Space does at the end of the
    /// pinyin line; what is going on (`footerHints`' note) and the detail on the right stay, and the rows as they are.
    public var withoutKeyHints: PanelModel {
        var model = self
        model.note = footerHints.note
        (model.footer, model.hints, model.candidatesHint) = ("", [], nil)
        return model
    }
}

/// What the panel shows, as text: as it is drawn (the Mac's `CandidateView`), and as the self-tests read it.
extension PanelModel {
    /// The line of input as the Mac draws it, on top (under where a conversation can go on): its prompt and its text,
    /// "▏" at its caret. Nil: none.
    public var inputLine: String? { input?.line }

    /// What the Mac shows on top, as text: where a conversation can go on, its title and its choices as lines (up to 4 on
    /// a line, more 3 a line, as they are laid out: each its key on a keycap and its name, `CandidateView.handoffTargets`),
    /// then the line of input (`inputLine`). Nil: neither.
    public var inputText: String? {
        var lines: [String] = []
        if let handoff {
            let labels = handoff.choices.map { $0.shortcut.isEmpty ? $0.name : $0.shortcut + " " + $0.name }
            let perLine = labels.count <= 4 ? 4 : 3
            lines.append(handoff.title)
            lines.append(stride(from: 0, to: labels.count, by: perLine)
                .map { labels[$0..<min($0 + perLine, labels.count)].joined(separator: "   ") }.joined(separator: "\n"))
        }
        if let inputLine { lines.append(inputLine) }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    /// The header's lines as the Mac draws them, one under the other; nil without.
    public var headerText: String? { header.isEmpty ? nil : header.joined(separator: "\n") }

    /// Whether the status says it is waiting for what comes (`.loading`: an answer, results, a command's output).
    public var isWaiting: Bool {
        if case .loading = status { return true }
        return false
    }

    /// The status's text as the Mac draws it (a list's items under it, after "· "); nil without one. An error's, without
    /// its "⚠︎".
    public var statusText: String? {
        switch status {
        case .none: return nil
        case let .loading(text), let .hint(text), let .error(text): return text
        case let .list(title, items): return title + "\n" + items.map { "· " + $0 }.joined(separator: "\n")
        }
    }
}
