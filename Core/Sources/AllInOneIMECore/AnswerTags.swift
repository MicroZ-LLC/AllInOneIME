import Foundation

/// An answer that is nothing but control tags (`<reasoning_effort>10</reasoning_effort>`, `<thinking>…</thinking>`
/// alone, `<foo/>`) is no answer: never shown or inserted. The command is asked again once, the same request to the same
/// backend; tags again (or nothing), it fails as an empty answer does (the panel's "No result", its retry key). One
/// place for every backend and every AI conversation (`Converter.generate`: questions, AI commands, `@reply`, prompt
/// commands). Tags among words ("use <br> here", HTML in a code answer) are an answer; so is an element holding words
/// (`<answer>The capital is Paris.</answer>`), one HTML element alone (`<br />`), markup where the request is about it,
/// and tags the request itself wrote (`@translate <p>Hello</p>`, a custom command's prompt asking for `<ul>`).
enum AnswerTags {
    private static let log = CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")

    /// Asks `attempt` (`again`: the second time, past any kept answer) and passes its updates on, an answer of only
    /// control tags (`isControl`, by `request`'s text: `request(_:input:turns:)`) asked again once: while one is coming
    /// in nothing of it is shown; the second such answer ends as an empty one.
    static func askingAgainOnce(request: [String],
                                _ attempt: @escaping @Sendable (_ again: Bool) -> AsyncThrowingStream<ConversionUpdate, Error>)
        -> AsyncThrowingStream<ConversionUpdate, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for again in [false, true] {
                        var tagsOnly = false
                        for try await update in attempt(again) {
                            let reading = read(text(of: update))
                            if !update.isFinal {
                                if !isControl(reading, request: request, final: false) { continuation.yield(update) }
                                continue
                            }
                            guard isControl(reading, request: request, final: true) else {
                                continuation.yield(update)
                                continue
                            }
                            tagsOnly = true
                            if again {
                                var none = update
                                (none.result, none.rawText) = (.empty, "")
                                continuation.yield(none)
                            }
                        }
                        guard tagsOnly, !again else { break }
                        // Never the text: only that it happened.
                        log.notice("AI answer: only control tags; asked again once")
                        try Task.checkCancellation()  // given up meanwhile: not asked again
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The answer's text: as it came, or, kept from before (`fromCache`, no raw text), its versions'.
    static func text(of update: ConversionUpdate) -> String {
        update.rawText.isEmpty ? update.result.versions.map(\.text).joined(separator: "\n") : update.rawText
    }

    /// What a text is, read from its start: words outside tags (`words`), nothing but whole elements (`tags`), or so
    /// far only elements with the last one not ended yet (`unended`: a streamed answer still coming in, or cut off).
    enum Reading: Equatable {
        case words
        case tags([Element])
        case unended([Element])
    }

    /// One element of an answer read as tags: its name, its text (nil: self-closing `<foo/>`; the text so far where it
    /// isn't closed), and whether it is closed.
    struct Element: Equatable {
        var name: String
        var content: String?
        var closed: Bool
    }

    /// The names of the tags a model writes about its own work (its reasoning, its effort): never an answer, whatever
    /// they hold. Compared without a namespace (`antml:thinking`), case ignored.
    static let controlNames: Set = [
        "thinking", "think", "thought", "thoughts", "reasoning", "reasoning_effort", "reflection", "scratchpad",
        "inner_monologue", "internal_monologue", "thinking_budget", "max_thinking_length",
    ]

    /// The names of the tags an answer comes wrapped in: an answer whatever they hold (`<answer>42</answer>` for "6×7?").
    static let answerNames: Set = ["answer", "final_answer", "result", "response", "output", "reply", "translation"]

    /// HTML's and SVG's elements: an answer of one alone (`<br />`, `<b>text</b>`), or any where the request is about
    /// markup (`markupWords`), is an answer.
    static let markupNames: Set = [
        "a", "abbr", "article", "aside", "b", "blockquote", "body", "br", "button", "caption", "circle", "code", "col", "dd",
        "del", "details", "div", "dl", "dt", "em", "figure", "footer", "form", "g", "h1", "h2", "h3", "h4", "h5", "h6", "head",
        "header", "hr", "html", "i", "img", "input", "ins", "kbd", "label", "li", "line", "link", "main", "mark", "meta", "nav",
        "ol", "option", "p", "path", "pre", "q", "rect", "s", "script", "section", "select", "small", "span", "strong",
        "style", "sub", "sup", "svg", "table", "tbody", "td", "text", "textarea", "th", "thead", "title", "tr", "u", "ul",
    ]
    static let markupWords = ["<", "html", "xml", "svg", "tag", "markup", "element", "标签", "标记", "元素"]

    /// The text a request gave the model, which may write tags it wants back: what was typed, each later round's
    /// instruction, a custom command's own prompt (`ownPrompts`).
    static func request(_ command: Command, input: String, turns: [Refinement.Turn]) -> [String] {
        [input] + turns.map(\.instruction) + [command.custom?.prompt].compactMap { $0 }
    }

    /// Whether `text`, all in, is no answer: only control tags (`isControl`).
    static func isTagsOnly(_ text: String, request: [String]) -> Bool {
        isControl(read(text), request: request, final: true)
    }

    /// The line a CLI's session is asked again with: its conversation has the tags it answered just before.
    static let askAgainNote = "(Your last reply was only a tag, not an answer. Answer the message above.)"

    /// `message` to a CLI's session, with `askAgainNote` after it when asked `again`.
    static func noted(_ message: String, again: Bool) -> String { again ? message + "\n\n" + askAgainNote : message }

    /// Whether `reading` is control tags only, by `request` (`final`: the answer is all in; else it is held back while it
    /// could still be). Never where the request wrote one of its tags. An element is a control one by its name
    /// (`controlNames`), or when it holds nothing or one short number (`<foo/>`, `<a>1</a>`: `isValue`); a markup
    /// element (`markupNames`) never where the request is about markup, nor alone in a finished answer. Cut off (all in
    /// but not closed): only control names. Still coming in: what could still be one.
    static func isControl(_ reading: Reading, request: [String], final: Bool) -> Bool {
        let elements: [Element]
        switch reading {
        case .words: return false
        case let .tags(all): elements = all
        case let .unended(all): elements = all
        }
        let asked = request.joined(separator: "\n").lowercased()
        let markup = markupWords.contains { asked.contains($0) }
        return !elements.isEmpty && elements.allSatisfy { element in
            let name = element.name.lowercased(), bare = String(name.split(separator: ":").last ?? Substring(name))
            if asked.contains("<" + name) { return false }
            if markupNames.contains(bare), markup || (final && elements.count == 1) { return false }
            if controlNames.contains(bare) { return true }
            if answerNames.contains(bare) { return false }
            if !element.closed, final { return false }
            return isValue(element.content)
        }
    }

    /// Nothing, or one short number (digits and `.,-+%:/_`): what a control tag holds. Never words, "…" or CJK text.
    static func isValue(_ content: String?) -> Bool {
        guard let content = content?.trimmingCharacters(in: .whitespacesAndNewlines), !content.isEmpty else { return true }
        return content.count <= 16 && content.allSatisfy { $0.isASCII && ($0.isNumber || ".,-+%:/_".contains($0)) }
    }

    /// `text` read from its start: whitespace and whole elements (`<name …>…</name>`, `<name/>`), nothing else, are
    /// tags; anything else is words. Empty text is words (no answer at all is the empty answer's case, not this one).
    static func read(_ text: String) -> Reading {
        var rest = Substring(text), elements: [Element] = []
        while true {
            rest = rest.drop(while: \.isWhitespace)
            guard !rest.isEmpty else { return elements.isEmpty ? .words : .tags(elements) }
            guard rest.first == "<" else { return .words }
            let afterBracket = rest.dropFirst()
            let name = String(afterBracket.prefix { $0.isLetter || $0.isNumber || "_-:.".contains($0) })
            guard let first = name.first else { return afterBracket.isEmpty ? .unended(elements) : .words }
            guard first.isLetter else { return .words }
            let afterName = afterBracket.dropFirst(name.count)
            guard let close = afterName.firstIndex(of: ">") else {
                return afterName.contains("<") ? .words : .unended(elements + [Element(name: name, content: "", closed: false)])
            }
            if afterName[..<close].contains("<") { return .words }
            if close > afterName.startIndex, afterName[afterName.index(before: close)] == "/" {
                elements.append(Element(name: name, content: nil, closed: true))
                rest = afterName[afterName.index(after: close)...]
                continue
            }
            let content = afterName[afterName.index(after: close)...]
            guard let end = content.range(of: "</" + name, options: .caseInsensitive) else {
                return .unended(elements + [Element(name: name, content: String(content), closed: false)])
            }
            let inside = String(content[..<end.lowerBound])
            let tail = content[end.upperBound...].drop(while: \.isWhitespace)
            guard let bracket = tail.first else { return .unended(elements + [Element(name: name, content: inside, closed: false)]) }
            guard bracket == ">" else { return .words }
            elements.append(Element(name: name, content: inside, closed: true))
            rest = tail.dropFirst()
        }
    }
}
