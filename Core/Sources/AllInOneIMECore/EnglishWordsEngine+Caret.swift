import Foundation

extension EnglishWordsEngine {
    /// librime's caret placed (`PinyinEngine.placeCaret`): its page then, laid out anew (words only with the caret at the
    /// end, `laidOutKey`).
    public func placeCaret(atLetter letter: Int) -> Bool { changing { base.placeCaret(atLetter: letter) } }
}
