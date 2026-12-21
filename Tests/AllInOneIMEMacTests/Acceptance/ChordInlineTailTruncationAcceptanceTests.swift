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

    static func isCJK(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            [0x3000...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0xFF00...0xFFEF].contains { $0.contains(Int(scalar.value)) }
        }
    }

    static func oneWordRule(_ text: String) -> String {
        var end: String.Index?
        for mark in [". ", "! ", "? "] {
            if let range = text.range(of: mark, options: .backwards), end.map({ range.upperBound > $0 }) ?? true { end = range.upperBound }
        }
        if let index = text.lastIndex(where: { "。！？".contains($0) }) {
            let after = text.index(after: index)
            if end.map({ after > $0 }) ?? true { end = after }
        }
        guard let end else { return text }
        let word = text[end...]
        guard !word.isEmpty, !word.contains(" "), !word.contains(where: isCJK) else { return text }
        return trimmedEnd(String(text[..<end]))
    }

    static func candidate(_ characters: [Character], _ count: Int) -> String? {
        let body = oneWordRule(trimmedEnd(String(characters[..<count])))
        return body.isEmpty ? nil : body + "…"
    }

    static func isBreak(_ characters: [Character], _ count: Int) -> Bool {
        let (before, after) = (characters[count - 1], characters[count])
        return before == " " || after == " " || isCJK(before) || isCJK(after)
    }

    static func expectedTail(_ sentence: String, limit: CGFloat) -> String {
        if width(sentence) <= limit { return sentence }
        let characters = Array(sentence)
        for count in stride(from: characters.count - 1, through: 1, by: -1) where isBreak(characters, count) {
            if let found = candidate(characters, count), width(found) <= limit { return found }
        }
        for count in stride(from: characters.count - 1, through: 1, by: -1) {
            if let found = candidate(characters, count), width(found) <= limit { return found }
        }
        return String(characters[0]) + "…"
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

    @Test func theParentheticalIsTheGroupWhoseOpeningParenthesisMatchesTheFinalOneByNesting() {
        #expect(ChordInlineText.withoutTrailingParenthetical("Foo (Bar (Baz))") == "Foo")
        #expect(ChordInlineText.withoutTrailingParenthetical("Name (a) b)") == "Name (a) b)")
        #expect(ChordInlineText.withoutTrailingParenthetical("Microsoft Outlook (Work Profile)") == "Microsoft Outlook")
        #expect(ChordInlineText.withoutTrailingParenthetical("企业微信（测试版）") == "企业微信")
        #expect(ChordInlineText.withoutTrailingParenthetical("(Beta)") == "(Beta)")
        #expect(ChordInlineText.withoutTrailingParenthetical("Foo (Bar（Baz）)") == "Foo")
        #expect(ChordInlineText.withoutTrailingParenthetical("Foo （Bar)") == "Foo")
        #expect(ChordInlineText.withoutTrailingParenthetical("Foo (a) (b (c))") == "Foo (a)")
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

    @Test func theSpecsExampleIsCutAfterWorkWithoutTheDanglingFirstWordOfTheLastSentence() {
        let sentence = "Microsoft Outlook uses ⌥␣, so the magic key doesn't work. Click Change."
        #expect(Self.width(sentence) > 392)
        let line = ChordInlineText.tailTruncated(sentence, width: 392, fontSize: 12)
        #expect(line == "Microsoft Outlook uses ⌥␣, so the magic key doesn't work…", "\(line)")
    }

    @Test func aLastSentenceThatKeepsOnlyItsFirstWordLosesThatWord() {
        let sentence = "Alpha beta gamma. Delta epsilon zeta eta theta"
        let oneWord = ChordInlineText.tailTruncated(sentence, width: Self.width("Alpha beta gamma. Delta…"), fontSize: 12)
        #expect(oneWord == "Alpha beta gamma…", "\(oneWord)")
        let twoWords = ChordInlineText.tailTruncated(sentence, width: Self.width("Alpha beta gamma. Delta epsilon…"), fontSize: 12)
        #expect(twoWords == "Alpha beta gamma. Delta epsilon…", "\(twoWords)")
        let exclaimed = ChordInlineText.tailTruncated("Alpha beta! Delta epsilon zeta eta", width: Self.width("Alpha beta! Delta…"), fontSize: 12)
        #expect(exclaimed == "Alpha beta…", "\(exclaimed)")
        let chinese = ChordInlineText.tailTruncated("第一句话。Hello world again and again", width: Self.width("第一句话。Hello…"), fontSize: 12)
        #expect(chinese == "第一句话…", "\(chinese)")
    }

    @Test func aSentenceWithoutASentenceEndIsNotAffectedByTheOneWordRule() {
        let sentence = "Alpha beta gamma delta epsilon zeta eta theta"
        let line = ChordInlineText.tailTruncated(sentence, width: Self.width("Alpha beta gamma…"), fontSize: 12)
        #expect(line == "Alpha beta gamma…", "\(line)")
    }

    @Test func aCutMayFallBetweenAnyTwoCharactersOfChineseAndJapaneseButNeverInsideALatinWordOrTheOpenBox() {
        let japanese = "Microsoft Outlook が ⌥␣ を使用中のため使えません。「変更」で直せます。"
        for limit in stride(from: 120, through: 330, by: 15) as StrideThrough<CGFloat> {
            let line = ChordInlineText.tailTruncated(japanese, width: limit, fontSize: 12)
            #expect(line == Self.expectedTail(japanese, limit: limit), "limit \(limit): \(line)")
            #expect(!line.hasSuffix("⌥…") && !line.hasSuffix("Outloo…") && !line.contains("Outl…"), "\(line)")
        }
        let wide = Self.width("Microsoft Outlook が ⌥␣ を使用中のため…")
        let line = ChordInlineText.tailTruncated(japanese, width: wide, fontSize: 12)
        #expect(line.contains("を使用中"), "the Japanese clause was cut away whole: \(line)")
    }

    @Test func aChineseNameKeepsTheChordWhenTheCutFallsInTheClause() {
        let sentence = "超长中文应用名称企业专业国际版本测试工具套件占用了 ⌥␣，魔法键现在不能用。请点「更换」。"
        let line = ChordInlineText.tailTruncated(sentence, width: Self.width("超长中文应用名称企业专业国际版本测试工具套件占用了 ⌥␣，魔法键…"), fontSize: 12)
        #expect(line.contains("⌥␣"), "\(line)")
        #expect(line == Self.expectedTail(sentence, limit: Self.width("超长中文应用名称企业专业国际版本测试工具套件占用了 ⌥␣，魔法键…")), "\(line)")
    }

    @Test func aLatinSentenceIsStillCutOnlyAtSpacesAndTheOpenBoxIsNeverSplit() {
        let sentence = "Microsoft Outlook uses ⌥␣, so the magic key doesn't work. Click Change."
        for limit in stride(from: 90, through: 380, by: 10) as StrideThrough<CGFloat> {
            let line = ChordInlineText.tailTruncated(sentence, width: limit, fontSize: 12)
            let body = String(line.dropLast())
            let rest = sentence.dropFirst(body.count)
            let atABreak = rest.first.map { $0 == " " || Self.trimmed.contains($0) } ?? true
            #expect(atABreak || body.count <= 1, "cut inside a word at limit \(limit): \(line)")
            #expect(line == Self.expectedTail(sentence, limit: limit), "limit \(limit): \(line)")
            #expect(!line.hasSuffix("⌥…"), "\(line)")
        }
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
