@testable import AllInOneIMECore
import Foundation
import Testing
@testable import AllInOneIMERime

extension RimeEngineTests {
    private static var chineseConfig: Config {
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.pinyinScheme = nil
        return config
    }

    @Test func selectedLettersTurnIntoChineseWithTheShippedDictionary() throws {
        let session = try RimeFixture.session()
        let converter = SelectionConverter(makeEngine: { session })
        for (letters, chinese) in [("nihao", "你好"), ("women mingtian dao", "我们明天到"), ("xi'an", "西安"), ("Nihao\n", "你好")] {
            #expect(converter.chinese(for: letters, config: Self.chineseConfig) == chinese, "\(letters)")
            #expect(!session.snapshot().isComposing && session.takeCommit() == nil, "nothing left after \(letters)")
        }
    }

    @Test func theLongestSelectionTurnsIntoChinese() throws {
        let session = try RimeFixture.session()
        let converter = SelectionConverter(makeEngine: { session })
        let sentence = "women mingtian dao"
        let longest = Array(repeating: sentence, count: PinyinSelection.maxLetters / 16).joined(separator: " ")
        let chinese = try #require(converter.chinese(for: longest, config: Self.chineseConfig))
        #expect(chinese.count == 5 * (PinyinSelection.maxLetters / 16), "\(chinese)")
        #expect(!session.snapshot().isComposing)
    }
}
