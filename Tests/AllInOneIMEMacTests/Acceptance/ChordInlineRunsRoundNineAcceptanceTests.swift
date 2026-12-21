import Foundation
import Testing

@testable import AllInOneIMEMac

struct ChordInlineRunsRoundNineAcceptanceTests {
    @Test func noGapGoesBeforeAChordThatFollowsFullWidthClausePunctuation() {
        #expect(ChordInlineText.runs("使います。⌥␣ を") == [.text("使います。⌥"), .openBox, .text(" を")])
        for mark in ["。", "、", "，", "；", "：", "！", "？"] {
            let runs = ChordInlineText.runs("按\(mark)⌥␣ x")
            #expect(runs == [.text("按\(mark)⌥"), .openBox, .text(" x")], "after \(mark): \(runs)")
        }
    }

    @Test func theGapAfterABoxBeforeSuchPunctuationStays() {
        #expect(ChordInlineText.runs("⌥␣，") == [.text("⌥"), .openBox, .gap, .text("，")])
        #expect(ChordInlineText.runs("⌥␣。") == [.text("⌥"), .openBox, .gap, .text("。")])
        #expect(ChordInlineText.runs("按 ⌥␣，再按 ⌘␣。") == [.text("按 ⌥"), .openBox, .gap, .text("，再按 ⌘"), .openBox, .gap, .text("。")])
    }

    @Test func aGapStillGoesBeforeAChordThatFollowsAnyOtherNonSpaceCharacter() {
        #expect(ChordInlineText.runs("按⌥␣") == [.text("按"), .gap, .text("⌥"), .openBox])
        #expect(ChordInlineText.runs("x⌘␣y") == [.text("x"), .gap, .text("⌘"), .openBox, .gap, .text("y")])
        #expect(ChordInlineText.runs("Pick ⌘␣.") == [.text("Pick ⌘"), .openBox, .gap, .text(".")])
        #expect(ChordInlineText.runs("a.⌘␣") == [.text("a."), .gap, .text("⌘"), .openBox])
    }

    @Test func theRoundEightExamplesStillHold() {
        #expect(ChordInlineText.runs("Press ⌥␣ anywhere to open the command panel.") == [.text("Press ⌥"), .openBox, .text(" anywhere to open the command panel.")])
        #expect(ChordInlineText.runs("在任意位置按 ⌥␣，打开命令面板。") == [.text("在任意位置按 ⌥"), .openBox, .gap, .text("，打开命令面板。")])
        #expect(ChordInlineText.runs("⌥␣ は Raycast が使用中。") == [.text("⌥"), .openBox, .text(" は Raycast が使用中。")])
        #expect(ChordInlineText.runs("⌘J is a menu shortcut.") == [.text("⌘J is a menu shortcut.")])
        #expect(ChordInlineText.runs("") == [])
    }

    @Test func theRunsKeepEveryCharacterOfTheNewSentences() {
        let sentences = ["使います。⌥␣ を", "聚焦占用了 ⌘␣，魔法键现在不能用。", "Saved. Spotlight still uses ⌘␣; turn it off in System Settings.", "已保存。聚焦仍在用 ⌘␣，请在系统设置里关掉它。"]
        for sentence in sentences {
            let rebuilt = ChordInlineText.runs(sentence).map { run -> String in
                switch run {
                case let .text(text): return text
                case .openBox: return "␣"
                case .gap: return ""
                }
            }.joined()
            #expect(rebuilt == sentence, "\(sentence) -> \(rebuilt)")
        }
    }
}
