import Foundation
import Testing
@testable import AllInOneIMECore

/// The versions an @question answer offers (`QuestionChat.Drafts`) stay what they were when a saved conversation is
/// opened again, and don't show for a moment while the answer comes in.
struct QuestionDraftsReviewTests {
    /// Two versions, each a code block whose text has lines of `---` (YAML front matter).
    private let frontMatter = """
        Two versions:

        ```drafts
        ```yaml
        ---
        title: Hello
        ---
        ```
        ---
        ```yaml
        ---
        title: Hi
        ---
        ```
        ```
        """

    @Test func versionsWithASeparatorLineAreReadAsTheyWereWritten() {
        let round = QuestionChat.Round(question: "front matter?", written: frontMatter)
        #expect(round.answer == "Two versions:")
        #expect(round.versions == ["---\ntitle: Hello\n---", "---\ntitle: Hi\n---"])
    }

    /// A saved conversation opened again (`Composer.loadThread`): its rounds written back (`QuestionChat.turns`) and read
    /// as the panel reads them (`QuestionChat.shown`) are the rounds saved, a version's `---` line no separator.
    @Test func aSavedRoundsVersionsComeBackTheSame() {
        let saved = [QuestionChat.Round(question: "front matter?", written: frontMatter),
                     QuestionChat.Round(question: "and a third?", answer: "Here:", versions: ["---\ntitle: Hey\n---", "title: Yo"])]
        let (first, turns, latest) = QuestionChat.turns(saved)
        let back = QuestionChat.shown(QuestionChat.rounds(first: first, turns: turns, latest: latest))
        #expect(back == saved, "\(back.map(\.versions))")
        // Saved again, the same.
        let again = QuestionChat.turns(back)
        #expect(QuestionChat.shown(QuestionChat.rounds(first: again.first, turns: again.turns, latest: again.latest)) == saved)
    }

    /// A version without such a line is written back as before: the block as the model writes it.
    @Test func aPlainVersionIsWrittenBackAsBefore() {
        #expect(QuestionChat.Drafts.text("Two:", versions: ["One", "Two"]) == "Two:\n\n```drafts\nOne\n---\nTwo\n```")
    }

    /// The answer streaming in, its text cut after every character: the versions the panel reads (`Converter.lines`,
    /// then `QuestionChat.shown`) never show and then go again. A bare "```" ending the text so far may be the start of
    /// the second version's "```swift", not the block's end.
    @Test func noVersionShowsAndGoesWhileTheAnswerComesIn() {
        let text = """
            Two versions:

            ```drafts
            First version
            ---
            ```swift
            print("hi")
            ```
            ```
            """
        var seen: [[String]] = []
        for end in text.indices.dropFirst() + [text.endIndex] {
            let complete = end == text.endIndex
            let lines = Converter.lines(String(text[..<end]), drafts: true, complete: complete)
            let versions = QuestionChat.shown([QuestionChat.Round(question: "q", answer: lines)], complete: complete)[0].versions
            if seen.last != versions { seen.append(versions) }
        }
        #expect(seen == [[], ["First version", "print(\"hi\")"]], "\(seen)")
    }
}
