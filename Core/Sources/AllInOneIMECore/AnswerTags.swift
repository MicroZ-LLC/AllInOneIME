import Foundation

/// An answer that is nothing but control tags (`<reasoning_effort>10</reasoning_effort>`, `<thinking>…</thinking>`
/// alone, `<foo/>`) is no answer: never shown or inserted. The command is asked again once, the same request to the same
/// backend; tags again (or nothing), it fails as an empty answer does (the panel's "No result", its retry key). One
/// place for every backend and every AI conversation (`Converter.generate`: questions, AI commands, `@reply`, prompt
/// commands). Tags among words ("use <br> here", HTML in a code answer) are an answer; so is an answer of tags the
/// request itself wrote (`@translate <p>Hello</p>`).
enum AnswerTags {
    private static let log = CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")

    /// What a text is, read from its start: words outside tags (`words`), nothing but whole tag elements (`tags`, their
    /// names), or so far only tags with the last one not ended yet (`unended`: a streamed answer still coming in).
    enum Reading: Equatable {
        case words
        case tags([String])
        case unended([String])
    }

    /// Asks `attempt` (`again`: the second time, past any kept answer) and passes its updates on, an answer of only
    /// control tags (`isControl`, by `request`'s text) asked again once: while one is coming in nothing of it is shown;
    /// the second such answer ends as an empty one.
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
                                if !holds(reading, request) { continuation.yield(update) }
                                continue
                            }
                            guard case let .tags(names) = reading, isControl(names, request: request) else {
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

    /// Whether a streamed answer coming in is held back: so far only tags, none of them the request's.
    static func holds(_ reading: Reading, _ request: [String]) -> Bool {
        switch reading {
        case .words: return false
        case let .tags(names), let .unended(names): return isControl(names, request: request)
        }
    }

    /// Whether tags named `names` are control tags: none of them written in the request.
    static func isControl(_ names: [String], request: [String]) -> Bool {
        !names.contains { name in request.contains { $0.range(of: "<" + name, options: .caseInsensitive) != nil } }
    }

    /// `text` read from its start: whitespace and whole elements (`<name …>…</name>`, `<name/>`), nothing else, are
    /// tags; anything else is words. Empty text is words (no answer at all is the empty answer's case, not this one).
    static func read(_ text: String) -> Reading {
        var rest = Substring(text), names: [String] = []
        while true {
            rest = rest.drop(while: \.isWhitespace)
            guard !rest.isEmpty else { return names.isEmpty ? .words : .tags(names) }
            guard rest.first == "<" else { return .words }
            let afterBracket = rest.dropFirst()
            let name = String(afterBracket.prefix { $0.isLetter || $0.isNumber || "_-:.".contains($0) })
            guard let first = name.first else { return afterBracket.isEmpty ? .unended(names) : .words }
            guard first.isLetter else { return .words }
            names.append(name)
            let afterName = afterBracket.dropFirst(name.count)
            guard let close = afterName.firstIndex(of: ">") else {
                return afterName.contains("<") ? .words : .unended(names)
            }
            if afterName[..<close].contains("<") { return .words }
            if close > afterName.startIndex, afterName[afterName.index(before: close)] == "/" {
                rest = afterName[afterName.index(after: close)...]
                continue
            }
            let content = afterName[afterName.index(after: close)...]
            guard let end = content.range(of: "</" + name, options: .caseInsensitive) else { return .unended(names) }
            let tail = content[end.upperBound...].drop(while: \.isWhitespace)
            guard let bracket = tail.first else { return .unended(names) }
            guard bracket == ">" else { return .words }
            rest = tail.dropFirst()
        }
    }
}
