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
    /// yet closed gives no versions and is hidden from the answer shown, as is a last line that may be starting its fence.
    public enum Drafts {
        /// The tag on the block's opening fence.
        public static let tag = "drafts"
        /// The line between two versions.
        public static let separator = "---"
        /// The most versions taken from a block.
        public static let limit = 5

        /// `text` (an answer all in) as the answer to show and the versions it offers (none: no valid block, and then
        /// the answer is `text`). The last block tagged `drafts` is the one read.
        public static func parse(_ text: String) -> (answer: String, versions: [String]) {
            parse(text, complete: true)
        }

        /// `parse`, `complete`: the answer is all in; else it is still coming in, and a block not yet closed is hidden
        /// and gives none. All in, a block never closed (the model forgot the fence, or ran out) gives no versions, and
        /// the answer is shown whole, as any other: no half block stays hidden for good. A block closed with no version in
        /// it is no block: its fence lines go, as the converter drops every other code fence (`Converter.lines`), and the
        /// answer reads as before 0.7.8.
        public static func parse(_ text: String, complete: Bool) -> (answer: String, versions: [String]) {
            var lines = text.components(separatedBy: "\n")
            if !complete, let last = lines.last, mayOpen(last, after: lines.dropLast()) {
                lines.removeLast()
                while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
            }
            guard let start = lines.lastIndex(where: isOpening) else { return (lines.joined(separator: "\n"), []) }
            // Still coming in: nothing of it yet. All in and never closed: the answer as it is.
            guard let end = lines[(start + 1)...].firstIndex(where: isClosing) else {
                return complete ? (text, []) : (trimmed(lines[..<start]), [])
            }
            let versions = items(lines[(start + 1)..<end])
            guard !versions.isEmpty else {
                lines.remove(at: end)
                lines.remove(at: start)
                return (lines.joined(separator: "\n"), [])
            }
            return ([trimmed(lines[..<start]), trimmed(lines[(end + 1)...])].filter { !$0.isEmpty }.joined(separator: "\n\n"), versions)
        }

        /// `answer` and `versions` as the model wrote them (`parse` the other way round): what an earlier round is in the
        /// request, and what a saved conversation goes on from.
        public static func text(_ answer: String, versions: [String]) -> String {
            guard !versions.isEmpty else { return answer }
            let block = "```\(tag)\n" + versions.joined(separator: "\n\(separator)\n") + "\n```"
            return answer.isEmpty ? block : answer + "\n\n" + block
        }

        /// Whether `line` opens the block: "```drafts", in any case, spaces around it or after the backticks.
        static func isOpening(_ line: String) -> Bool {
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.hasPrefix("```") else { return false }
            return line.dropFirst(3).trimmingCharacters(in: .whitespaces).lowercased() == tag
        }

        /// Whether `line` closes it: "```" alone.
        static func isClosing(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespacesAndNewlines) == "```" }

        /// Whether the last line so far (`line`, `before` it the others) may be the start of the opening fence, still
        /// coming in: "`", "``", "```d" … "```draft", or "```" where it would open a fence (not close one: an even
        /// number of fences before it).
        private static func mayOpen(_ line: String, after before: ArraySlice<String>) -> Bool {
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !line.isEmpty, ("```" + tag).hasPrefix(line), line != "```" + tag else { return false }
            guard line == "```" else { return true }
            return before.filter { $0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") }.count % 2 == 0
        }

        /// The block's lines as its versions: split at `separator` lines, each trimmed, the empty ones left out, at
        /// most `limit`.
        private static func items(_ lines: ArraySlice<String>) -> [String] {
            var out: [String] = [], current: [String] = []
            for line in lines + [separator] {
                guard line.trimmingCharacters(in: .whitespacesAndNewlines) == separator else {
                    current.append(line)
                    continue
                }
                let item = trimmed(current[...])
                if !item.isEmpty { out.append(item) }
                current = []
            }
            return Array(out.prefix(limit))
        }

        private static func trimmed(_ lines: ArraySlice<String>) -> String {
            lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
