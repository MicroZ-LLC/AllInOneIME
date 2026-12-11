import Foundation

extension QuestionChat {
    /// The finished versions an @question answer offers when the user is writing something for the field (an email, a
    /// reply, a post: `Prompt`'s @question instructions), to insert as they are, as a coding agent offers options to pick
    /// from (owner, 0.7.8). The model ends its answer with one fenced block tagged `drafts`, the versions split by a line
    /// of `---`:
    ///
    ///     ```drafts
    ///     First version
    ///     ---
    ///     Second version
    ///     ```
    ///
    /// The block is taken out of the answer shown, its versions become the rows to pick. An answer without one (a
    /// question answered, a model that ignored the format) is shown as it always was. Read as it streams in: a block not
    /// yet closed gives no versions and is hidden from the answer shown (as is a line that is starting its fence).
    public enum Drafts {
        /// The tag on the block's opening fence.
        public static let tag = "drafts"
        /// The line between two versions.
        public static let separator = "---"
        /// The most versions taken from a block.
        public static let limit = 5

        /// `text` (an answer as far as it has come) as the answer to show and the versions it offers (none: no block).
        /// The last block tagged `drafts` is the one read; one closed with no version in it is no block (the answer is
        /// shown as written), one not yet closed is hidden and gives none.
        public static func parse(_ text: String) -> (answer: String, versions: [String]) {
            var lines = text.components(separatedBy: "\n")
            // A last line starting the fence ("```dr") while it streams in: not shown, to come back as what it turns out to be.
            if let last = lines.last, last.hasPrefix("```d"), opening.hasPrefix(last.trimmingCharacters(in: .whitespaces).lowercased()) {
                lines.removeLast()
            }
            guard let start = lines.lastIndex(where: isOpening) else { return (lines.joined(separator: "\n"), []) }
            let before = lines[..<start].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let end = lines[(start + 1)...].firstIndex(where: isClosing) else { return (before, []) }
            let versions = items(Array(lines[(start + 1)..<end]))
            guard !versions.isEmpty else { return (text, []) }
            let after = lines[(end + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            return ([before, after].filter { !$0.isEmpty }.joined(separator: "\n\n"), versions)
        }

        /// `answer` and `versions` as the model wrote them (`parse` the other way round): what an earlier round is in the
        /// request, so that the model knows what it offered.
        public static func text(_ answer: String, versions: [String]) -> String {
            guard !versions.isEmpty else { return answer }
            let block = "```\(tag)\n" + versions.joined(separator: "\n\(separator)\n") + "\n```"
            return answer.isEmpty ? block : answer + "\n\n" + block
        }

        private static let opening = "```" + tag

        private static func isOpening(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces).lowercased() == opening }

        private static func isClosing(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces) == "```" }

        /// The block's lines as its versions: split at `separator` lines, each trimmed, the empty ones left out.
        private static func items(_ lines: [String]) -> [String] {
            var out: [String] = [], current: [String] = []
            for line in lines + [separator] {
                guard line.trimmingCharacters(in: .whitespaces) == separator else {
                    current.append(line)
                    continue
                }
                let item = current.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !item.isEmpty { out.append(item) }
                current = []
            }
            return Array(out.prefix(limit))
        }
    }
}
