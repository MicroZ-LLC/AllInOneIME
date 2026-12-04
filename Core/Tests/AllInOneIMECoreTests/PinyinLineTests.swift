import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// The pinyin line in syllables, as Apple's Pinyin shows it (PinyinLine.swift): the engine's line read into what is
/// picked and the syllables, the line with the caret at a boundary or inside a syllable, where ← goes, and full pinyin's
/// letters in syllables where the engine's aren't known. The behaviour in a field: PinyinCaretDisplayAcceptanceTests.
struct PinyinLineTests {
    typealias Whole = PinyinLine.Whole

    @Test func theEnginesLineIsReadIntoSyllables() {
        let plain = Whole("zhe shi xi tong pin yin")
        #expect(plain.picked.isEmpty && plain.syllables.map(\.text) == ["zhe", "shi", "xi", "tong", "pin", "yin"] && plain.end.isEmpty)
        #expect(plain.syllables.map(\.before) == ["", " ", " ", " ", " ", " "] && plain.letters == 18)
        let picked = Whole("但我知道w da")
        #expect(picked.picked == "但我知道" && picked.syllables == [.init("w", before: ""), .init("da")] && picked.letters == 7)
        let typed = Whole("xi'an'")
        #expect(typed.syllables == [.init("xi", before: ""), .init("an", before: "'")] && typed.end == "'")
        let zhuyin = Whole("ㄋㄧˇ ㄏㄠˇ")
        #expect(zhuyin.picked.isEmpty && zhuyin.syllables.map(\.text) == ["ㄋㄧˇ", "ㄏㄠˇ"])
    }

    @Test func theLineAtABoundaryAndInsideASyllable() {
        let whole = Whole("zhe shi xi tong pin yin")
        let cases: [(Int, String, Int)] = [
            (18, "zhe shi xi tong pin yin", 23), (8, "zhe shi xi tong pin yin", 10), (0, "zhe shi xi tong pin yin", 0),
            (9, "zhe shi xi to n g pin yin", 12), (10, "zhe shi xi t on g pin yin", 14), (7, "zhe shi xi tong pin yin", 9),
            (1, "zh e shi xi tong pin yin", 1), (99, "zhe shi xi tong pin yin", 23),
        ]
        for (letters, text, caret) in cases {
            let line = whole.line(caretAfter: letters)
            #expect(line.text == text && line.caret == caret, "after \(letters): \(line)")
        }
        let picked = Whole("但我知道w da")
        #expect(picked.line(caretAfter: 4) == ("但我知道w da", 4) && picked.line(caretAfter: 6) == ("但我知道w da", 7))
        #expect(Whole("xi'an").line(caretAfter: 2) == ("xi'an", 2) && Whole("xi'an").line(caretAfter: 3) == ("xi'an", 4))
        #expect(Whole("xi'").line(caretAfter: 2) == ("xi'", 3))
    }

    @Test func leftGoesToTheSyllableBoundaryBeforeTheCaret() {
        let whole = Whole("zhe shi xi tong pin yin")
        #expect([18, 15, 13, 12, 10, 8, 7, 6, 1, 0].map(whole.syllableStart(before:)) == [15, 12, 12, 8, 8, 6, 6, 3, 0, nil])
        let picked = Whole("但我知道w da")
        #expect([7, 6, 5, 4].map(picked.syllableStart(before:)) == [5, 5, 4, nil])
    }

    @Test func fullPinyinsLettersInSyllables() {
        let cases: [(String, [String])] = [
            ("zheshixitongpinyin", ["zhe", "shi", "xi", "tong", "pin", "yin"]), ("xian", ["xian"]), ("fangan", ["fang", "an"]),
            ("xianggang", ["xiang", "gang"]), ("dwzdwda", ["d", "w", "z", "d", "w", "da"]), ("zhongguoren", ["zhong", "guo", "ren"]),
            ("jianianhua", ["jia", "nian", "hua"]), ("zhshi", ["zh", "shi"]), ("nve", ["nve"]), ("lue", ["lue"]),
        ]
        for (letters, syllables) in cases {
            #expect(PinyinLine.split(letters) == syllables, "\(letters): \(String(describing: PinyinLine.split(letters)))")
        }
        for letters in ["", "Ni", "xi'an", "ni3"] { #expect(PinyinLine.split(letters) == nil, "\(letters)") }
    }

    /// A letter typed with the caret inside (the engine writes the rest as typed until its caret is at an end again): the
    /// line is full pinyin's letters in syllables, the caret after the letter.
    @Test func aLetterTypedInsideKeepsTheLineInSyllables() {
        let engine = CaretEngine("zheshixitngpinyin", ends: [3, 6, 8, 9, 11, 14, 17])
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.horizontalCandidates = true
        composer.refreshEngineState()
        #expect(composer.markedText == "zhe shi xi t ng pin yin" && composer.markedCursor == 23)
        _ = composer.placeCaret(atIndex: 12)
        #expect(composer.markedText == "zhe shi xi t ng pin yin" && composer.markedCursor == 12 && engine.caret == 9)
        _ = composer.handleKeyDown(k("o"))
        #expect(engine.rawInput == "zheshixitongpinyin" && engine.caret == 10)
        #expect(composer.markedText == "zhe shi xi t on g pin yin" && composer.markedCursor == 14, "\(composer.markedText)")
    }

    /// Wubi's codes have no syllables: the engine's own line.
    @Test func wubisCodesAreTheEnginesOwn() {
        let engine = CaretEngine("wqvb", ends: [4])
        let composer = Composer(engine: engine, actionKey: .enter)
        composer.pinyinScheme = .wubi
        composer.horizontalCandidates = true
        composer.refreshEngineState()
        _ = composer.placeCaret(atIndex: 2)
        #expect(composer.markedText == "wqvb" && composer.markedCursor == 2 && engine.caret == 2)
    }
}
