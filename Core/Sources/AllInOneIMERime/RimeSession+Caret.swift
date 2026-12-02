import AllInOneIMECore
import Foundation

extension RimeSession {
    /// A click in the pinyin line (`PinyinEngine.placeCaret`): librime's ← → a letter at a time (`PinyinCaret.place`),
    /// never before where what is picked ends (the composition's selection starts there: "但我知道|w da").
    public func placeCaret(atLetter letter: Int) -> Bool {
        let state = snapshot()
        guard state.isComposing, let composition = composition() else { return false }
        let picked = Self.characterOffset(utf8: composition.selection.lowerBound, in: state.preedit)
        return PinyinCaret.place(self, atLetter: letter, start: PinyinCaret.letters(before: picked, in: state.preedit))
    }
}
