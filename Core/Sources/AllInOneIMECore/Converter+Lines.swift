import Foundation

extension Converter {
    /// A command's answer as text safe to insert, its line breaks kept (code, steps): controls go, tabs
    /// become 4 spaces, a Markdown code fence line the model wrote anyway goes, trailing spaces and runs
    /// of blank lines are trimmed; indentation stays. A terminal still gets it on one line (the controller).
    /// `drafts`: an @question's answer, whose block of versions to insert keeps its fences (`QuestionChat.Drafts`: the
    /// panel reads it out of the answer shown); once it is all in (`complete`), a block never closed is no block, and its
    /// fence goes as any other. A code block in one of its versions keeps its fences there too (`QuestionChat.Drafts`
    /// tells them from the block's: `isNested`, all in a "```" alone too: `bareOpenings`), and they go with the block's when
    /// it is no block.
    static func lines(_ text: String, drafts: Bool = false, complete: Bool = true) -> String {
        var kept: [String] = [], inBlock = false, nested = false
        // The fences kept of the block open, its own first.
        var fences: [Int] = []
        // Its lines as `QuestionChat.Drafts` reads them, the same on every platform.
        let lines = QuestionChat.Drafts.lines(text)
        let openings = drafts && complete ? QuestionChat.Drafts.bareOpenings(lines) : []
        for (index, line) in lines.enumerated() {
            guard line.trimmingCharacters(in: .whitespaces).hasPrefix("```") else {
                kept.append(line)
                continue
            }
            if inBlock, QuestionChat.Drafts.isNested(line, nested: &nested, opens: openings.contains(index)) {
                fences.append(kept.count)
            } else if drafts, inBlock ? QuestionChat.Drafts.isClosing(line) : QuestionChat.Drafts.isOpening(line) {
                inBlock.toggle()
                fences = inBlock ? [kept.count] : []
            } else {
                continue
            }
            kept.append(line)
        }
        if inBlock, complete { for index in fences.reversed() { kept.remove(at: index) } }
        let all = kept
            .map { line -> String in
                let cleaned = CandidateParser.stripControls(line.replacingOccurrences(of: "\t", with: "    "))
                return String(cleaned.reversed().drop(while: { $0 == " " }).reversed())
            }
        var out: [String] = []
        for line in all where !(line.isEmpty && (out.last?.isEmpty ?? true)) { out.append(line) }
        while out.last?.isEmpty == true { out.removeLast() }
        return out.joined(separator: "\n")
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
