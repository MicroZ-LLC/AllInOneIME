import Testing
@testable import AllInOneIMECore

/// A line edited as a text field (`LineEditor`, the conversation's next question): the caret and the selection in
/// Characters, moves by a character, a word and to the ends, and what one undo takes back.
struct LineEditorTests {
    @Test func typingGoesAtTheCaretInPlaceOfTheSelection() {
        var line = LineEditor("hello world")
        line.move(.word, forward: false, extending: false)
        line.insert("big ", as: .typing)
        #expect(line.text == "hello big world" && line.caret == 10 && line.selection == nil)
        line.move(.word, forward: false, extending: true)
        #expect(line.selection == 6..<10 && line.selectedText == "big ")
        line.insert("small ", as: .typing)
        #expect(line.text == "hello small world" && line.caret == 12)
    }

    @Test func insertionKeepsWithinTheLimit() {
        var line = LineEditor("abcd")
        line.move(.character, forward: false, extending: true)
        let inserted = line.insert("XYZ", as: .other, limit: 5)
        #expect(inserted)
        #expect(line.text == "abcXY" && line.caret == 5)
        let full = line.insert("Q", as: .typing, limit: 5)
        #expect(!full, "full: nothing goes in")
        #expect(line.text == "abcXY")
    }

    @Test func deleteBackwardTakesTheSelectionElseOneCharacter() {
        var line = LineEditor("A👩🏽‍💻🇨🇦B")
        line.move(.character, forward: false, extending: false)
        let deleted = line.deleteBackward()
        #expect(deleted && line.text == "A👩🏽‍💻B" && line.caret == 2)
        line.selectAll()
        let selectionDeleted = line.deleteBackward()
        #expect(selectionDeleted && line.text.isEmpty && line.caret == 0)
        let atStart = line.deleteBackward()
        #expect(!atStart, "nothing before the caret")
    }

    @Test func aPlainMoveCollapsesTheSelectionToItsEnd() {
        var line = LineEditor("one two three")
        line.move(.line, forward: false, extending: true)
        #expect(line.selection == 0..<13 && line.caret == 0)
        line.move(.character, forward: true, extending: false)
        #expect(line.selection == nil && line.caret == 13)
        line.move(.word, forward: false, extending: true)
        line.move(.word, forward: false, extending: false)
        #expect(line.caret == 4, "⌥← from the selection's start: the word before it (\(line.caret))")
    }

    @Test func wordsStopAtSpacesMarksAndChineseRuns() {
        let text = Array("say 你好，world_1 !")
        #expect(LineEditor.wordStart(before: text.count, in: text) == 7)
        #expect(LineEditor.wordStart(before: 7, in: text) == 4)
        #expect(LineEditor.wordStart(before: 4, in: text) == 0)
        #expect(LineEditor.wordEnd(after: 0, in: text) == 3)
        #expect(LineEditor.wordEnd(after: 3, in: text) == 6)
        #expect(LineEditor.wordEnd(after: 6, in: text) == 14)
        #expect(LineEditor.wordEnd(after: 14, in: text) == text.count)
    }

    @Test func runsOfTypingAndOfDeletingAreOneStepEachEverythingElseItsOwn() {
        var line = LineEditor()
        for c in "abc" { line.insert(String(c), as: .typing) }
        line.deleteBackward()
        line.deleteBackward()
        line.insert("XY", as: .other)
        #expect(line.text == "aXY")
        let undidPaste = line.undo()
        #expect(undidPaste && line.text == "a")
        let undidDeleting = line.undo()
        #expect(undidDeleting && line.text == "abc")
        let undidTyping = line.undo()
        #expect(undidTyping && line.text.isEmpty)
        let nothingLeft = line.undo()
        #expect(!nothingLeft)
        let redid = line.redo()
        #expect(redid && line.text == "abc" && line.caret == 3)
        // A move ends a run: what is typed after it is a step of its own.
        line.move(.character, forward: false, extending: false)
        line.insert("!", as: .typing)
        line.move(.line, forward: true, extending: false)
        line.insert("?", as: .typing)
        #expect(line.text == "ab!c?")
        let undidQuestionMark = line.undo()
        #expect(undidQuestionMark && line.text == "ab!c" && line.caret == 4)
        let redidQuestionMark = line.redo()
        #expect(redidQuestionMark && line.text == "ab!c?")
        let undidAgain = line.undo()
        #expect(undidAgain && line.canRedo)
        // A new edit drops what could be redone.
        line.insert("z", as: .typing)
        let redidAfterEdit = line.redo()
        #expect(!line.canRedo && !redidAfterEdit)
    }

    @Test func undoBringsBackTheSelectionACutTook() {
        var line = LineEditor("abcd")
        line.move(.character, forward: false, extending: true)
        line.move(.character, forward: false, extending: true)
        let cut = line.cut()
        #expect(cut == "cd" && line.text == "ab")
        let undidCut = line.undo()
        #expect(undidCut && line.text == "abcd" && line.selection == 2..<4 && line.caret == 2)
        let redidCut = line.redo()
        #expect(redidCut && line.text == "ab" && line.selection == nil)
        let nothingCut = line.cut()
        #expect(nothingCut == nil, "nothing selected: nothing cut")
    }

    @Test func pinyinShowsAtTheCaretInPlaceOfTheSelection() {
        var line = LineEditor("ABCD")
        line.move(.character, forward: false, extending: false)
        line.move(.character, forward: false, extending: true)
        let shown = line.shown(composing: "ni")
        #expect(shown.text == "ABniD" && shown.caret == 4 && shown.selection == nil)
        let plain = line.shown(composing: nil)
        #expect(plain.text == "ABCD" && plain.caret == 2 && plain.selection == 2..<3)
    }
}

/// Text that joins the Character before or after it into one (a combining accent, a keycap's marks, a skin tone, a second
/// regional indicator, a virama, Hangul jamo), typed or pasted: the text has fewer Characters than were inserted, and the
/// caret, the selection and every range stay within it (review of 0.7.8: the caret past the end crashed the next key).
struct LineEditorJoiningTests {
    /// The caret and the selection within the text, and the text still edits.
    func valid(_ line: LineEditor) -> Bool {
        (0...line.text.count).contains(line.caret)
            && line.selection.map { $0.lowerBound >= 0 && $0.upperBound <= line.text.count && !$0.isEmpty } != false
    }

    static let joining: [(before: String, inserted: String)] = [
        ("e", "\u{301}"), ("1", "\u{FE0F}\u{20E3}"), ("👍", "\u{1F3FD}"), ("\u{1F1E8}", "\u{1F1E6}"),
        ("क", "\u{94D}\u{937}"), ("\u{1100}", "\u{1161}\u{11A8}"),
    ]

    @Test(arguments: joining)
    func textJoiningTheCharacterBeforeLeavesTheCaretAfterIt(_ item: (before: String, inserted: String)) {
        var line = LineEditor("x" + item.before)
        line.insert(item.inserted, as: .other)
        #expect(line.text == "x" + item.before + item.inserted)
        #expect(valid(line) && line.caret == line.text.count, "\(line.caret) of \(line.text.count)")
        line.move(.character, forward: false, extending: true)
        #expect(valid(line) && line.selectedText == String(line.text.last ?? " "))
        line.insert("Z", as: .typing)
        // A virama joins the consonants around it where the Unicode tables Swift has are 15.1's or later (GB9c).
        let joined = ("x" + item.before + item.inserted).count == 2
        #expect(valid(line) && (!joined || line.text == "xZ" && line.caret == 2), "\(line.text)")
        line.undo()
        #expect(valid(line) && line.text == "x" + item.before + item.inserted)
        line.undo()
        #expect(valid(line) && line.text == "x" + item.before && line.caret == 2)
    }

    @Test func textJoiningTheCharacterAfterLeavesTheCaretValid() {
        var line = LineEditor("\u{1F1E6}")
        line.move(.line, forward: false, extending: false)
        line.insert("\u{1F1E8}", as: .other)
        #expect(line.text == "🇨🇦" && valid(line))
        line.insert("Z", as: .typing)
        #expect(valid(line) && line.text.contains("Z"))
        line.move(.character, forward: false, extending: true)
        #expect(valid(line) && line.selectedText != nil)
        line.deleteBackward()
        #expect(valid(line))
    }

    @Test func typedScalarsOneAtATimeJoin() {
        var line = LineEditor()
        for scalar in "e\u{301}👍\u{1F3FD}".unicodeScalars { line.insert(String(scalar), as: .typing) }
        #expect(line.text == "é👍🏽" && valid(line) && line.caret == 2)
        line.deleteBackward()
        #expect(line.text == "é" && valid(line) && line.caret == 1)
    }

    @Test func deletingWhatSeparatedTwoCharactersThatThenJoin() {
        var line = LineEditor("a\u{1F1E8}x\u{1F1E6}")
        line.move(.character, forward: false, extending: false)
        line.deleteBackward()
        #expect(line.text == "a🇨🇦" && line.text.count == 2 && valid(line))
        line.move(.character, forward: false, extending: true)
        #expect(valid(line) && line.selectedText != nil)
    }

    @Test func pinyinShownBesideAJoiningMarkKeepsTheCaretInTheText() {
        var line = LineEditor("\u{301}x")
        line.move(.line, forward: false, extending: false)
        let shown = line.shown(composing: "ni")
        #expect(shown.text == "ni\u{301}x" && (0...shown.text.count).contains(shown.caret), "\(shown.caret) of \(shown.text.count)")
    }
}
