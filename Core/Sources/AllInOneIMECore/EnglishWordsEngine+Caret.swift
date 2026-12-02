import Foundation

extension EnglishWordsEngine {
    /// librime's caret placed (`PinyinEngine.placeCaret`): its page then, laid out anew (words only with the caret at the
    /// end, `laidOutKey`), the highlight on its first row (a word that comes first, else librime's first). Where the
    /// caret already was, a row past the first highlighted goes back to the first all the same, though librime's own
    /// highlight may be on its first candidate already (a word before it: "Bedrock", then librime's).
    public func placeCaret(atLetter letter: Int) -> Bool {
        let shown = snapshot()
        let browsed = shown.highlighted != 0 || shown.pageNumber != 0
        guard changing({ base.placeCaret(atLetter: letter) }) || browsed else { return false }
        laidOutFor = nil
        return true
    }
}
