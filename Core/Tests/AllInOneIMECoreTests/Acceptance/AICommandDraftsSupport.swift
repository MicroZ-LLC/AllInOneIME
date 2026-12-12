import Foundation
@testable import AllInOneIMECore

/// 0.7.8 (AI commands, spec rules 9 and 10): `@improve`, `@translate` and every other AI command ask for their versions in
/// the `drafts` block of #290, and the conversation reads the versions it offers out of the answer. Acceptance tests that
/// stubbed tagged lines ("EN: …", "STYLE_X: …") and read `result.versions` stub this block instead and read the versions
/// as the conversation does.
enum AIDrafts {
    /// A `drafts` block of `versions`, each after a "label: …" line when `labels` has one for it.
    static func block(_ versions: [String], labels: [String] = []) -> String {
        let parts = versions.enumerated().map { index, text in
            labels.indices.contains(index) ? "label: \(labels[index])\n\(text)" : text
        }
        return "```drafts\n" + parts.joined(separator: "\n---\n") + "\n```"
    }

    /// The answer an AI command's request got, as the converter gives it (the answer as one line, or none).
    static func answer(_ result: ConversionResult) -> String {
        result.versions.map(\.text).joined(separator: "\n")
    }

    /// The versions the conversation offers for `result` (their labels read out), in order.
    static func versions(_ result: ConversionResult, complete: Bool = true) -> [String] {
        AICommand.round(question: "", written: answer(result), complete: complete).versions.map { AICommand.labelled($0).text }
    }

    /// The labels of those versions ("" for one without).
    static func labels(_ result: ConversionResult) -> [String] {
        AICommand.round(question: "", written: answer(result), complete: true).versions.map { AICommand.labelled($0).label }
    }
}
