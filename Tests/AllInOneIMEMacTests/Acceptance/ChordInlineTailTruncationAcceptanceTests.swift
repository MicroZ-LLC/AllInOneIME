import AppKit
import Foundation
import Testing

@testable import AllInOneIMEMac

@MainActor
struct ChordInlineTailTruncationAcceptanceTests {
    static let trimmed: Set<Character> = [" ", ".", ",", ";", ":", "!", "?", "。", "，", "、", "；", "：", "！", "？"]

    static func width(_ text: String) -> CGFloat { ChordInlineText.width(text, fontSize: 12) }

    static func trimmedEnd(_ text: String) -> String {
        var result = Substring(text)
        while let last = result.last, trimmed.contains(last) { result = result.dropLast() }
        return String(result)
    }

    static func expectedTail(_ sentence: String, limit: CGFloat) -> String {
        if width(sentence) <= limit { return sentence }
        let spaces = sentence.indices.filter { sentence[$0] == " " }.reversed()
        for space in spaces {
            let candidate = trimmedEnd(String(sentence[..<space]))
            if !candidate.isEmpty, width(candidate + "…") <= limit { return candidate + "…" }
        }
        for count in stride(from: sentence.count - 1, through: 1, by: -1) {
            let candidate = trimmedEnd(String(sentence.prefix(count)))
            if !candidate.isEmpty, width(candidate + "…") <= limit { return candidate + "…" }
        }
        return String(sentence.prefix(1)) + "…"
    }

    @Test func theMinimumNameLengthIsSixteen() {
        #expect(ChordInlineText.minimumNameLength == 16)
    }

    @Test func aTrailingParentheticalGroupAndTheWhitespaceBeforeItAreDropped() {
        #expect(ChordInlineText.withoutTrailingParenthetical("Microsoft Outlook (Work Profile)") == "Microsoft Outlook")
        #expect(ChordInlineText.withoutTrailingParenthetical("企业微信（测试版）") == "企业微信")
        #expect(ChordInlineText.withoutTrailingParenthetical("Tool(Beta)") == "Tool")
        #expect(ChordInlineText.withoutTrailingParenthetical("Tool  \t(Beta)") == "Tool")
        #expect(ChordInlineText.withoutTrailingParenthetical("Name (A) (B)") == "Name (A)")
        #expect(ChordInlineText.withoutTrailingParenthetical("Contoso Remote Desktop Connection Manager (Enterprise Edition)")
                == "Contoso Remote Desktop Connection Manager")
    }

    @Test func aNameThatDoesNotEndInAParenthesisOrWouldBeEmptyIsUnchanged() {
        for name in ["Raycast", "Microsoft Outlook", "Name (A) tail", "(Beta)", " (Beta)", "（测试版）", "", "Name ("] {
            #expect(ChordInlineText.withoutTrailingParenthetical(name) == name, "\"\(name)\"")
        }
    }

    @Test func aSentenceThatFitsIsReturnedUnchanged() {
        let sentence = "Raycast uses ⌥␣. Change it there, or pick another."
        #expect(ChordInlineText.tailTruncated(sentence, width: 412, fontSize: 12) == sentence)
        #expect(ChordInlineText.tailTruncated(sentence, width: Self.width(sentence), fontSize: 12) == sentence)
    }

    @Test func theSpecsExampleIsCutAtAWordBoundaryAfterWork() {
        let sentence = "Microsoft Outlook uses ⌥␣, so the magic key doesn't work. Click Change."
        #expect(Self.width(sentence) > 392)
        let line = ChordInlineText.tailTruncated(sentence, width: 392, fontSize: 12)
        #expect(line.hasPrefix("Microsoft Outlook uses ⌥␣, so the magic key doesn't work"), "\(line)")
        #expect(line.hasSuffix("…") && !line.contains("Change"), "\(line)")
        #expect(line == Self.expectedTail(sentence, limit: 392), "\(line)")
    }

    @Test(arguments: [60, 120, 200, 260, 330, 392] as [CGFloat])
    func aLongSentenceIsCutAtTheLongestWordBoundaryThatFitsWithTheEllipsis(_ limit: CGFloat) {
        let sentence = "Microsoft Outlook uses ⌥␣, so the magic key doesn't work. Click Change."
        let line = ChordInlineText.tailTruncated(sentence, width: limit, fontSize: 12)
        #expect(line.hasSuffix("…"), "\(line)")
        #expect(sentence.hasPrefix(String(line.dropLast())), "not a prefix of the sentence: \(line)")
        #expect(Self.width(line) <= limit, "\(line) is \(Self.width(line)) pt wide, limit \(limit)")
        #expect(line == Self.expectedTail(sentence, limit: limit), "\(line), wanted \(Self.expectedTail(sentence, limit: limit))")
        let body = String(line.dropLast())
        #expect(body.last.map { !Self.trimmed.contains($0) } ?? false, "trailing space or punctuation before the …: \(line)")
    }

    @Test(arguments: [30, 80, 150, 220] as [CGFloat])
    func aSentenceWithoutSpacesIsCutAtTheLongestPrefixOfWholeCharacters(_ limit: CGFloat) {
        let sentence = "聚焦占用了⌘␣，魔法键现在不能用。请点「更换」。"
        let line = ChordInlineText.tailTruncated(sentence, width: limit, fontSize: 12)
        #expect(line.hasSuffix("…"), "\(line)")
        #expect(sentence.hasPrefix(String(line.dropLast())), "\(line)")
        #expect(Self.width(line) <= limit, "\(line) is \(Self.width(line)) pt wide, limit \(limit)")
        #expect(line == Self.expectedTail(sentence, limit: limit), "\(line), wanted \(Self.expectedTail(sentence, limit: limit))")
    }

    @Test func whenNoWordBoundaryPrefixFitsTheCharactersAreCut() {
        let sentence = "Supercalifragilisticexpialidocious uses ⌥␣."
        let limit = Self.width("Supercalifra…")
        let line = ChordInlineText.tailTruncated(sentence, width: limit, fontSize: 12)
        #expect(line.hasSuffix("…") && line.count > 2, "\(line)")
        #expect(sentence.hasPrefix(String(line.dropLast())), "\(line)")
        #expect(Self.width(line) <= limit, "\(line)")
        #expect(line == Self.expectedTail(sentence, limit: limit), "\(line)")
    }

    @Test func theResultIsNeverEmptyEvenForATinyWidth() {
        for sentence in ["Microsoft Outlook uses ⌥␣.", "聚焦占用了 ⌘␣。"] {
            let line = ChordInlineText.tailTruncated(sentence, width: 1, fontSize: 12)
            #expect(line.count >= 2 && line.hasSuffix("…"), "\(line)")
            #expect(line.hasPrefix(String(sentence.prefix(1))), "\(line)")
        }
    }
}
