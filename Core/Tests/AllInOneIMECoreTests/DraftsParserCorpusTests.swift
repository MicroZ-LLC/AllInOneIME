import Foundation
import Testing
@testable import AllInOneIMECore

/// One answer and how it is read (`DraftsParserCorpusTests`): where it comes from, the text as the model wrote it, how it
/// ended, the versions and answer an AI command's conversation reads out of it, and (where given) `@question`'s.
struct DraftsCase: Sendable, CustomTestStringConvertible {
    var name: String
    var text: String
    var stop: String? = "end_turn"
    var versions: [String]
    var answer = ""
    var question: [String]?

    var testDescription: String { name }
}

/// Every answer the reviews of 0.7.8's drafts block found misread (the first review's findings 2, 9 and 10, the
/// second's and the third's, and the cases quoted in them), read as the rules of `QuestionChat.Drafts.Scanner` say: by
/// the provider's path all in (`Converter.whole`, then `Converter.lines`, then `AICommand.round`) and `@question`'s.
/// Where a bare "```" in a "```drafts" block is meant as code, the block ends there (Markdown's reading, rule 3); the same
/// answer with a "````drafts" block reads the code as code.
struct DraftsParserCorpusTests {
    static let corpus: [DraftsCase] = blockNeverClosed + codeInAVersion + cutOff + codeAfterTheBlock + fences + reviewOf308

    /// The first review's finding 2: a block never closed (the model forgot the fence, or ran out in its only version).
    static let blockNeverClosed = [
        DraftsCase(name: "1st review #2: never closed, end_turn",
                   text: "Here are your versions:\n```drafts\nlabel: Formal\nDear Ann, the meeting moved.\n---\nlabel: Short\nMeeting moved to Friday.",
                   versions: ["label: Formal\nDear Ann, the meeting moved.", "label: Short\nMeeting moved to Friday."],
                   answer: "Here are your versions:", question: []),
        DraftsCase(name: "1st review #2: never closed, cut off in its only version",
                   text: "Here are your versions:\n```drafts\nlabel: Formal\nDear Ann, the meeting moved", stop: "max_tokens",
                   versions: ["label: Formal\nDear Ann, the meeting moved"], answer: "Here are your versions:"),
        DraftsCase(name: "rule 5: text before the block, a --- in it too, is never a version",
                   text: "Intro line\n---\nlabel: X\n```drafts\nA\n---\nB",
                   versions: ["A", "B"], answer: "Intro line\n---\nlabel: X", question: []),
        DraftsCase(name: "3rd review #2: a second block cut off in its only version keeps the first block's",
                   text: "```drafts\nlabel: A\nVersion A.\n```\n```drafts\nlabel: B\nHalf written", stop: "max_tokens",
                   versions: ["label: A\nVersion A."]),
        DraftsCase(name: "3rd review #2, end_turn: the second block, closed where the answer ends, is the one read",
                   text: "```drafts\nlabel: A\nVersion A.\n```\n```drafts\nlabel: B\nHalf written",
                   versions: ["label: B\nHalf written"], question: ["label: A\nVersion A."]),
    ]

    /// The first review's finding 9 and the second's and third's cases after it: a code block with no language in a
    /// version, in a "```drafts" block (it ends there) and in a "````drafts" one (it is code).
    static let codeInAVersion = [
        DraftsCase(name: "1st review #9, ```: the bare fence ends the block",
                   text: "```drafts\nlabel: Command\nRun this:\n```\nls -la\n```\nthen tell me.\n---\nlabel: Short\nRun ls -la.\n```",
                   versions: ["label: Command\nRun this:"], answer: "ls -la\nthen tell me.\n---\nlabel: Short\nRun ls -la.",
                   question: ["label: Command\nRun this:"]),
        DraftsCase(name: "1st review #9, ````: code in the first version, then the second",
                   text: "````drafts\nlabel: Command\nRun this:\n```\nls -la\n```\nthen tell me.\n---\nlabel: Short\nRun ls -la.\n````",
                   versions: ["label: Command\nRun this:\nls -la\nthen tell me.", "label: Short\nRun ls -la."],
                   question: ["label: Command\nRun this:\nls -la\nthen tell me.", "label: Short\nRun ls -la."]),
        DraftsCase(name: "3rd review #1.3, ```: never closed, the bare fence ends the block",
                   text: "```drafts\nlabel: Command\nRun this:\n```\nls -la",
                   versions: ["label: Command\nRun this:"], answer: "ls -la", question: ["label: Command\nRun this:"]),
        DraftsCase(name: "3rd review #1.3, ````: never closed in its code, closed there",
                   text: "````drafts\nlabel: Command\nRun this:\n```\nls -la",
                   versions: ["label: Command\nRun this:\nls -la"], question: []),
        DraftsCase(name: "2nd review: a whole bare code block in a block never closed, ```",
                   text: "```drafts\nlabel: A\nRun:\n```\nls\n```\n---\nlabel: B\nOther.",
                   versions: ["label: A\nRun:"], answer: "ls\n---\nlabel: B\nOther."),
        DraftsCase(name: "2nd review: a whole bare code block in a block never closed, ````",
                   text: "````drafts\nlabel: A\nRun:\n```\nls\n```\n---\nlabel: B\nOther.",
                   versions: ["label: A\nRun:\nls", "label: B\nOther."], question: []),
        DraftsCase(name: "2nd review: the last version's code and a line after it, closed, ```",
                   text: "```drafts\nlabel: Command\nRun this:\n```\nls -la\n```\nthen tell me.\n```",
                   versions: ["label: Command\nRun this:"], answer: "ls -la\nthen tell me."),
        DraftsCase(name: "2nd review: the last version's code and a line after it, closed, ````",
                   text: "````drafts\nlabel: Command\nRun this:\n```\nls -la\n```\nthen tell me.\n````",
                   versions: ["label: Command\nRun this:\nls -la\nthen tell me."], question: ["label: Command\nRun this:\nls -la\nthen tell me."]),
        DraftsCase(name: "2nd review: the last version's code and a line after it, never closed, ````",
                   text: "````drafts\nlabel: A\nVersion A.\n---\nlabel: B\nRun:\n```\nls\n```\nthen tell me.",
                   versions: ["label: A\nVersion A.", "label: B\nRun:\nls\nthen tell me."]),
        DraftsCase(name: "rule 3: code with a language in a ``` block, a --- and a bare fence of its own in it",
                   text: "Here:\n```drafts\nRun this:\n```swift\nlet a = 1\n---\nlet b = 2\n```\nThen ship.\n---\nSecond\n```",
                   versions: ["Run this:\nlet a = 1\n---\nlet b = 2\nThen ship.", "Second"], answer: "Here:",
                   question: ["Run this:\nlet a = 1\n---\nlet b = 2\nThen ship.", "Second"]),
    ]

    /// Cut off at the token limit: the first review's finding 10, the second's and the third's cases.
    static let cutOff = [
        DraftsCase(name: "1st review #10: a --- in the cut version's code is not where the cut is",
                   text: "```drafts\nlabel: A\nVersion A.\n---\nlabel: B\nThe config:\n```yaml\n---\nkey: val", stop: "max_tokens",
                   versions: ["label: A\nVersion A."]),
        DraftsCase(name: "1st review #10, end_turn: that --- stays in the version",
                   text: "```drafts\nlabel: A\nVersion A.\n---\nlabel: B\nThe config:\n```yaml\n---\nkey: val",
                   versions: ["label: A\nVersion A.", "label: B\nThe config:\n---\nkey: val"]),
        DraftsCase(name: "3rd review #1.3b and 2nd review, ```: the bare fence closed the block before the cut",
                   text: "```drafts\nlabel: A\nVersion A.\n---\nlabel: B\nUse this config.\n```\n---\nkey: val", stop: "max_tokens",
                   versions: ["label: A\nVersion A.", "label: B\nUse this config."], answer: "---\nkey: val"),
        DraftsCase(name: "3rd review #1.3b and 2nd review, ````: cut off in B's code, B goes",
                   text: "````drafts\nlabel: A\nVersion A.\n---\nlabel: B\nUse this config.\n```\n---\nkey: val", stop: "max_tokens",
                   versions: ["label: A\nVersion A."]),
        DraftsCase(name: "3rd review #1.2: a closed block, its last line ending in a colon, a note cut off after it",
                   text: "```drafts\nlabel: Formal\nDear Sir or Madam:\n---\nlabel: Casual\nHi team:\n```\nI kept both short because",
                   stop: "max_tokens", versions: ["label: Formal\nDear Sir or Madam:", "label: Casual\nHi team:"],
                   answer: "I kept both short because"),
        DraftsCase(name: "3rd review #1.2: the same, cut off right after the closing fence",
                   text: "```drafts\nlabel: Formal\nDear Sir or Madam:\n---\nlabel: Casual\nHi team:\n```", stop: "max_tokens",
                   versions: ["label: Formal\nDear Sir or Madam:", "label: Casual\nHi team:"]),
        DraftsCase(name: "3rd review of #302 (16): a note cut off after a closed block",
                   text: "```drafts\nlabel: Formal\nVersion A.\n---\nlabel: Casual\nVersion B.\n```\nI kept both versions short because you asked for",
                   stop: "max_tokens", versions: ["label: Formal\nVersion A.", "label: Casual\nVersion B."],
                   answer: "I kept both versions short because you asked for"),
        DraftsCase(name: "3rd review of #302 (16): a second block cut off in its version B",
                   text: "```drafts\nOld version.\n```\n```drafts\nlabel: A\nVersion A.\n---\nlabel: B\nHalf written", stop: "max_tokens",
                   versions: ["label: A\nVersion A."]),
        DraftsCase(name: "3rd review of #302 (16): a second bare code block cut off with a --- in it, ```",
                   text: "```drafts\nlabel: A\nVersion A.\n---\nlabel: B\nFirst:\n```\nls\n```\nSecond:\n```\n---\nkey: val",
                   stop: "max_tokens", versions: ["label: A\nVersion A.", "label: B\nFirst:"], answer: "ls\nSecond:\n---\nkey: val"),
        DraftsCase(name: "3rd review of #302 (16): a second bare code block cut off with a --- in it, ````",
                   text: "````drafts\nlabel: A\nVersion A.\n---\nlabel: B\nFirst:\n```\nls\n```\nSecond:\n```\n---\nkey: val",
                   stop: "max_tokens", versions: ["label: A\nVersion A."]),
        DraftsCase(name: "#38: versions with no fence cut off lose the last", text: "One.\n---\nTwo, cut", stop: "max_tokens",
                   versions: ["One."]),
    ]

    /// A code block after the block: the second and third reviews' cases.
    static let codeAfterTheBlock = [
        DraftsCase(name: "2nd review (13): a note and a bare code block after a closed block",
                   text: "```drafts\nSend this.\n```\nOr run it yourself:\n```\nsend --now\n```",
                   versions: ["Send this."], answer: "Or run it yourself:\nsend --now", question: ["Send this."]),
        DraftsCase(name: "3rd review of #302 (17): a bare code block after it with a --- in it",
                   text: "```drafts\nSend this.\n```\nOr use this config:\n```\n---\nkey: value\n```",
                   versions: ["Send this."], answer: "Or use this config:\n---\nkey: value", question: ["Send this."]),
        DraftsCase(name: "3rd review of #302 (17): an empty bare code block after it",
                   text: "```drafts\nSend this.\n```\nOr leave it blank:\n```\n```",
                   versions: ["Send this."], answer: "Or leave it blank:", question: ["Send this."]),
        DraftsCase(name: "3rd review #1.1: the last line ends in a colon, a bash block after the block",
                   text: "```drafts\nDear team:\n```\nOr run this:\n```bash\nls -la\n```",
                   versions: ["Dear team:"], answer: "Or run this:\nls -la", question: ["Dear team:"]),
        DraftsCase(name: "3rd review #1.1: a full-width colon, a bare block after the block",
                   text: "```drafts\nlabel: Greeting\n各位好：\n```\n或者用这段命令：\n```\necho hi\n```",
                   versions: ["label: Greeting\n各位好："], answer: "或者用这段命令：\necho hi", question: ["label: Greeting\n各位好："]),
    ]

    /// Fences by their length (rules 1 to 3).
    static let fences = [
        DraftsCase(name: "rule 3: code in a version closes only with a fence as long as its own",
                   text: "```drafts\nA:\n````md\n```\nx\n```\n````\n---\nB\n```",
                   versions: ["A:\n```\nx\n```", "B"], question: ["A:\n```\nx\n```", "B"]),
        // An AI command's answer with no block is versions with no fence around them: its code's lines are a version's
        // as they are (rule 3), as in a block (review of #308: the converter keeps its fences for that reading).
        DraftsCase(name: "rule 2: \"```drafts\" in a code block of the answer is its code",
                   text: "Example:\n````markdown\n```drafts\nA\n```\n````",
                   versions: ["Example:\n```drafts\nA\n```"], question: []),
        DraftsCase(name: "rule 3: a longer bare fence closes the block", text: "```drafts\nOne\n---\nTwo\n`````\nAfter.",
                   versions: ["One", "Two"], answer: "After.", question: ["One", "Two"]),
        DraftsCase(name: "rule 2: the tag in any case, spaces around the fences", text: "Done.\n  ```` Drafts \nOne\n---\nTwo\n  ````  ",
                   versions: ["One", "Two"], answer: "Done.", question: ["One", "Two"]),
    ]

    /// The review of #308: versions with no block whose code has a "---" in it (its finding 2), and an opening fence the
    /// converter reads only once its controls are gone (its finding 3).
    static let reviewOf308 = [
        DraftsCase(name: "#308 review 2: no block, a --- in a version's code is the code's",
                   text: "label: Config\n```yaml\na: 1\n---\nb: 2\n```",
                   versions: ["label: Config\na: 1\n---\nb: 2"], question: []),
        DraftsCase(name: "#308 review 2: no block, a version with code, then another",
                   text: "label: Config\n```yaml\na: 1\n---\nb: 2\n```\n---\nlabel: Other\nSecond",
                   versions: ["label: Config\na: 1\n---\nb: 2", "label: Other\nSecond"], question: []),
        DraftsCase(name: "#308 review 2: the same cut off, the last version goes",
                   text: "label: Config\n```yaml\na: 1\n---\nb: 2\n```\n---\nlabel: Other\nSecond", stop: "max_tokens",
                   versions: ["label: Config\na: 1\n---\nb: 2"]),
        DraftsCase(name: "#308 review 3: an opening fence in directional isolates, never closed",
                   text: "Intro:\n\u{2066}```drafts\u{2069}\nlabel: A\nOne\n---\nlabel: B\nTwo",
                   versions: ["label: A\nOne", "label: B\nTwo"], answer: "Intro:", question: []),
        DraftsCase(name: "#308 review 3: the same cut off, the last version goes",
                   text: "Intro:\n\u{2066}```drafts\u{2069}\nlabel: A\nOne\n---\nlabel: B\nTwo", stop: "max_tokens",
                   versions: ["label: A\nOne"], answer: "Intro:"),
    ]

    /// An AI command's answer as the provider's is read all in (`Converter.runCommand`: `whole`, then `lines`), then as
    /// the conversation reads it.
    static func aiRound(_ text: String, stop: String?) -> QuestionChat.Round {
        let kept = Converter.whole(text, ai: true, stopReason: stop).map { Converter.lines($0, drafts: true, unfenced: true) } ?? ""
        return AICommand.round(question: "q", written: kept, complete: true)
    }

    @Test(arguments: corpus)
    func readAsTheRulesSay(_ item: DraftsCase) {
        let round = Self.aiRound(item.text, stop: item.stop)
        #expect(round.versions == item.versions, "\(item.name): \(round.versions)")
        #expect(round.answer == item.answer, "\(item.name): \(round.answer.debugDescription)")
        if let question = item.question {
            let read = QuestionChat.Round(question: "q", written: Converter.lines(item.text, drafts: true, complete: true))
            #expect(read.versions == question, "\(item.name): \(read.versions)")
        }
    }

    /// Whatever was read, written back (an earlier round in a request, a saved conversation: `Round.written`) and read
    /// again, it is the same; the converter's text reads the same once more; and while the answer streams in, versions
    /// once shown never go again.
    @Test(arguments: corpus)
    func readTheSameEveryWay(_ item: DraftsCase) {
        let round = Self.aiRound(item.text, stop: item.stop)
        let again = AICommand.round(question: "q", written: round.written, complete: true)
        #expect(again.versions == round.versions && again.answer == round.answer, "\(item.name): \(again)")
        if !round.versions.isEmpty { #expect(QuestionChat.Drafts.parse(round.written) == (round.answer, round.versions)) }
        for complete in [true, false] {
            for unfenced in [false, true] {
                let lines = Converter.lines(item.text, drafts: true, unfenced: unfenced, complete: complete)
                #expect(Converter.lines(lines, drafts: true, unfenced: unfenced, complete: complete) == lines, "\(item.name), complete: \(complete)")
            }
        }
        var shownAI = false, shownQuestion = false
        for end in item.text.indices.dropFirst() {
            let lines = Converter.lines(String(item.text[..<end]), drafts: true, complete: false)
            let ai = AICommand.round(question: "q", written: Converter.lines(String(item.text[..<end]), drafts: true, unfenced: true, complete: false),
                                     complete: false).versions
            let question = QuestionChat.Drafts.parse(lines, complete: false).versions
            #expect(!shownAI || !ai.isEmpty, "\(item.name): AI versions went at \(item.text[..<end].debugDescription)")
            #expect(!shownQuestion || !question.isEmpty, "\(item.name): versions went at \(item.text[..<end].debugDescription)")
            // An AI command's answer with no block yet is one version as it comes in (rule 10), until a block opens: its
            // fence read as it is coming in (rule 7: "```drafts" not ended yet waits).
            let inBlock = !QuestionChat.Drafts.scan(QuestionChat.Drafts.settled(QuestionChat.Drafts.lines(lines), complete: false)).blocks.isEmpty
            shownAI = shownAI || inBlock && !ai.isEmpty
            shownQuestion = shownQuestion || !question.isEmpty
        }
    }

    /// Review of #308 (5): versions with no block coming in, a "---" not yet ended waits as it does in a block: the
    /// version before it never shows a "-" or "--" that is the separator's start.
    @Test func aSeparatorComingInWithNoBlockWaits() {
        for text in ["A\n-", "A\n--", "A\n---", "A\n---\n", "A\n---\nB"] {
            let round = AICommand.round(question: "q", written: text, complete: false)
            #expect(round.versions.first == "A", "\(text.debugDescription): \(round.versions)")
            let converted = Converter.lines(text, drafts: true, unfenced: true, complete: false)
            let shown = AICommand.round(question: "q", written: converted, complete: false)
            #expect(shown.versions.first == "A", "\(converted.debugDescription): \(shown.versions)")
        }
    }

    /// Second review of #308 (4): a code fence whose tag starts with "drafts" ("```drafts.txt"), its line not yet ended,
    /// may still be either: it waits until its tag is known, so that an AI command's versions with no block never go and
    /// come back as it comes in (they read ["Example:"], [], ["Example:"]). Third review: with spaces before its tag too
    /// ("```` drafts.txt"), which a fence's tag goes without.
    @Test(arguments: ["```", "```` "])
    func aCodeFenceTaggedLikeTheBlockWaitsUntilItsTagIsKnown(_ opening: String) throws {
        let ticks = String(opening.prefix { $0 == "`" })
        let text = "Example:\n\(opening)drafts.txt\ncode\n\(ticks)"
        let fence = try #require(text.range(of: opening))
        for tag in ["draft", "drafts", "drafts.txt"] {
            let prefix = String(text[..<fence.upperBound]) + tag
            let round = AICommand.round(question: "q", written: prefix, complete: false)
            #expect(round.versions == ["Example:"], "\(prefix.debugDescription): \(round.versions)")
        }
        var shown = false
        for end in text.indices.dropFirst() {
            let prefix = String(text[..<end])
            let direct = AICommand.round(question: "q", written: prefix, complete: false).versions
            let converted = AICommand.round(question: "q", written: Converter.lines(prefix, drafts: true, unfenced: true, complete: false),
                                            complete: false).versions
            #expect(!shown || !direct.isEmpty && !converted.isEmpty, "\(prefix.debugDescription): \(direct), \(converted)")
            shown = shown || !direct.isEmpty
        }
        #expect(Self.aiRound(text, stop: "end_turn").versions == ["Example:\ncode"])
        // Its line ended, it is what it says: a block of versions, opened.
        #expect(AICommand.round(question: "q", written: "Example:\n\(opening)drafts\n", complete: false).versions.isEmpty)
    }
}
