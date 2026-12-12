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
