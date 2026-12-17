import Foundation

extension Converter {
    /// A command's answer as text safe to insert, its line breaks kept (code, steps): controls go, tabs
    /// become 4 spaces, a Markdown code fence line the model wrote anyway goes, trailing spaces and runs
    /// of blank lines are trimmed; indentation stays. A terminal still gets it on one line (the controller).
    /// `drafts`: an @question's answer, whose block of versions to insert keeps its fences (`QuestionChat.Drafts`: the
    /// panel reads it out of the answer shown), the fences of the code in its versions and every line between them too,
    /// read as the panel reads them (`Drafts.Scanner`, on the lines as cleaned); once it is all in (`complete`), a block
    /// never closed is no block, and its fences go as any other. `unfenced` too: an AI command's, whose answer with no
    /// block is its versions with no fence around them (`AICommand.round`), every fence of their code kept for it. Still
    /// coming in, a last line that has ended (the text's own last one dropped, or blank) and that the panel would hold
    /// back as not ended (`Drafts.lastMayChange`: the block's "```" or "```drafts", a "---") keeps its line break.
    static func lines(_ text: String, drafts: Bool = false, unfenced: Bool = false, complete: Bool = true) -> String {
        let lines = cleaned(text)
        let blocks = drafts ? QuestionChat.Drafts.blockLines(lines, complete: complete, unfenced: unfenced) : []
        var out: [String] = [], lastKept = false
        for (index, line) in lines.enumerated() {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```"), !blocks.contains(index) { continue }
            if line.isEmpty, out.last?.isEmpty ?? true { continue }
            out.append(line)
            lastKept = index == lines.count - 1 && !line.isEmpty
        }
        while out.last?.isEmpty == true { out.removeLast() }
        let ended = drafts && !complete && !lastKept && QuestionChat.Drafts.lastMayChange(out, unfenced: unfenced)
        return out.joined(separator: "\n") + (ended ? "\n" : "")
    }

    /// `text`'s lines as `QuestionChat.Drafts` reads them (the same on every platform), cleaned as `lines` has them:
    /// controls gone, tabs as 4 spaces, no spaces at their ends. Whatever reads a block of versions in an answer before
    /// `lines` does (`whole`, `sessionStream`) reads these, so that each finds the fences it finds (review of #308: a
    /// fence in directional isolates was a fence only once they were gone).
    static func cleaned(_ text: String) -> [String] {
        QuestionChat.Drafts.lines(text).map { line -> String in
            let cleaned = CandidateParser.stripControls(line.replacingOccurrences(of: "\t", with: "    "))
            return String(cleaned.reversed().drop(while: { $0 == " " }).reversed())
        }
    }

    /// When the model hit the token limit, its last line was cut off mid-sentence: drop it rather
    /// than offer a truncated sentence as a finished candidate.
    static let maxOutputBytes = 32 * 1024

    static func finalResult(_ text: String, stopReason: String?, output: OutputLanguage? = .english,
                            translations: [OutputLanguage] = []) -> ConversionResult {
        guard stopReason == "max_tokens" else {
            return CandidateParser.parse(text, isFinal: true, output: output, translations: translations)
        }
        var result = CandidateParser.parse(text, isFinal: false, output: output, translations: translations)
        result.versions = result.versions.filter { $0.isComplete }
        result.translations = result.translations.filter { $0.line.isComplete }
        result.rewrites = result.rewrites.filter { $0.line.isComplete }
        return result
    }
}

/// Tiny LRU keyed by string; recency tracked with an ordered array (capacity is small).
struct LRUCache: Sendable {
    let capacity: Int
    private var values: [String: ConversionResult] = [:]
    private var order: [String] = []

    init(capacity: Int) { self.capacity = capacity }

    mutating func get(_ key: String) -> ConversionResult? {
        guard let value = values[key] else { return nil }
        touch(key)
        return value
    }

    mutating func set(_ key: String, _ value: ConversionResult) {
        values[key] = value
        touch(key)
        while order.count > capacity {
            values.removeValue(forKey: order.removeFirst())
        }
    }

    private mutating func touch(_ key: String) {
        order.removeAll { $0 == key }
        order.append(key)
    }
}
