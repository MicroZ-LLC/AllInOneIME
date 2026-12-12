import Foundation

/// `@reportissue`'s draft (0.7.8): the user writes one sentence, or nothing; the input method collects what helps
/// reproduce the problem (`Context`: the event trace, the app, the recent problems; the diagnostics with the input scheme)
/// and has the AI write the issue from it, in English: a title of at most `maxTitleLength` characters and the sections
/// "What happened", "Steps to reproduce" (from the trace) and "What you expected". Without the AI (none allowed in the
/// app, a request that fails or takes more than `timeout`) the template is the draft (`template`): the sentence its title
/// and what happened, the trace its steps. Either way the page is only opened: the user submits it on GitHub.
///
/// What goes to the AI is the sentence and those facts (`prompt`), nothing else typed; the request goes the way every AI
/// command's does (the user's own provider, "Hide sensitive info" over it, never from an app with No AI).
public enum IssueDraft {
    /// The longest an AI's title may be, in characters.
    public static let maxTitleLength = 80
    /// How long the AI has to answer before the template is used instead.
    public static let timeout: TimeInterval = 20

    /// What the input method collected when the report was started.
    public struct Context: Equatable, Sendable {
        /// `ReportTrace.lines`, oldest first.
        public var trace: [String]
        /// The bundle id of the app the report was started in; nil: none known.
        public var frontApp: String?
        /// `RecentProblems.lines`.
        public var problems: [String]

        public init(trace: [String] = [], frontApp: String? = nil, problems: [String] = []) {
            self.trace = trace
            self.frontApp = frontApp
            self.problems = problems
        }

        /// The lines under the diagnostics: the app, then the problems.
        public var facts: [String] {
            ["Front app: " + (frontApp.flatMap { $0.isEmpty ? nil : $0 } ?? "-")] + problems
        }
    }

    /// The template: `sentence` as the title (one line) and as what happened, the trace as the steps, the facts and the
    /// diagnostics under them.
    public static func template(sentence: String, context: Context, diagnostics: IssueReport.Diagnostics) -> IssueReport {
        IssueReport(title: sentence, sentence: sentence, diagnostics: diagnostics, facts: context.facts, trace: context.trace)
    }

    /// The AI's draft, as far as it has come (`answer`), on `report` (the template): its title (else the template's, cut
    /// to `maxTitleLength`) and its sections. Nil when it has no sections yet: the template stays.
    public static func written(_ answer: String, onto report: IssueReport) -> IssueReport? {
        let parsed = parse(answer)
        guard !parsed.body.isEmpty else { return nil }
        var written = report
        written.title = String(IssueReport.oneLine(parsed.title.isEmpty ? report.title : parsed.title).prefix(maxTitleLength))
        written.written = parsed.body
        return written
    }

    /// An answer's title (its "Title:" line, without Markdown's marks) and the rest, trimmed. Without a "Title:" line, a
    /// first line that isn't a heading is the title.
    public static func parse(_ answer: String) -> (title: String, body: String) {
        var lines = answer.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        guard let first = lines.first else { return ("", "") }
        let marks = CharacterSet(charactersIn: "#*_` \t\"")
        let plain = first.trimmingCharacters(in: marks)
        var title = ""
        if plain.lowercased().hasPrefix("title:") {
            title = String(plain.dropFirst("title:".count)).trimmingCharacters(in: marks)
            lines.removeFirst()
        } else if !first.hasPrefix("#") {
            title = plain
            lines.removeFirst()
        }
        let body = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (title, body)
    }

    /// Whether `sentence` reads as English: its letters all Latin ASCII ("é" is another language's). An empty one is.
    public static func isEnglish(_ sentence: String) -> Bool {
        sentence.unicodeScalars.allSatisfy { !CharacterSet.letters.contains($0) || $0.isASCII }
    }

    /// What the AI is told to do.
    public static let system = """
        You write a bug report for AllInOneIME, a macOS input method, from what its user wrote (one sentence in any \
        language, or nothing) and the facts the input method collected. Reply in English, in exactly this form and \
        nothing else:
        Title: <what went wrong, one line, at most 80 characters>

        ### What happened

        <one or two sentences>

        ### Steps to reproduce

        1. <a step>

        ### What you expected

        <one sentence>

        Write the steps from the event trace: it lists, oldest first, how many seconds before the report each event \
        was, and only kinds of events (a key's class such as "letter", never which letter; a candidate's place; a \
        command's kind), never the text. Name the app by its bundle id only when it matters. Don't invent what the \
        facts don't say: where something isn't known, say so briefly. No other sections, no preamble, no closing remarks.
        """

    /// The request's text: the user's sentence, then the facts (the input scheme, the app, the recent problems, the
    /// trace, the diagnostics). Nothing else typed is in it.
    public static func prompt(for report: IssueReport) -> String {
        var parts = ["The user's words: " + (report.sentence.isEmpty ? "(none)" : report.sentence)]
        parts.append("Facts:\n" + report.facts.map { "- " + $0 }.joined(separator: "\n"))
        parts.append("Event trace (oldest first, seconds before the report):\n"
                     + (report.trace.isEmpty ? "- (nothing recorded)" : report.trace.map { "- " + $0 }.joined(separator: "\n")))
        parts.append("Diagnostics:\n" + report.lines.map { "- " + $0 }.joined(separator: "\n"))
        return parts.joined(separator: "\n\n")
    }

    /// What the report's panel shows of a draft being written (`answer`): its title so far and the first `lines` lines of
    /// its sections, without their Markdown headings' marks.
    public static func preview(_ answer: String, lines limit: Int = 3) -> (title: String, lines: [String]) {
        let parsed = parse(answer)
        return (IssueReport.oneLine(parsed.title), firstLines(of: parsed.body, limit: limit))
    }

    /// The first `limit` lines of a draft's sections that say something, without Markdown headings' marks.
    public static func firstLines(of body: String, limit: Int = 3) -> [String] {
        let lines = body.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "#").union(.whitespaces)) }
            .filter { !$0.isEmpty && !$0.hasPrefix("<!--") }
        return Array(lines.prefix(limit))
    }
}
