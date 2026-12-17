import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The drafts block's reading (`QuestionChat.Drafts.Scanner`) on versions made at random from lines that read otherwise
/// in a block (fences of 3 and 4 backticks, with and without an info string, `---`, colons, the tag), seeded, the same on
/// every run: what is written is read back as it was, all in, streaming and cut off.
struct DraftsParserPropertyTests {
    /// SplitMix64: the same numbers from the same seed everywhere.
    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    /// The lines versions are made of. None ends in a space (`Converter.lines` trims those).
    static let pool = ["Dear team,", "label: Formal", "label:", "Run this:", "key: value", "a: b: c", "各位好：", "Thanks!",
                       "---", "--", "----", "--- not a separator", "- item", "```", "```swift", "```drafts", "````", "````md",
                       "````drafts", "```inline```", "``", "`code` here", "~~~", "  indented", ""]

    /// Answers around the block: no fence in them (`Converter.lines` drops the answer's), a `---` and colons in some.
    static let answers = ["", "Here are three versions.", "Sure:\n\nTwo paragraphs --- with dashes", "label: not a version\n---\nstill the answer"]

    /// `count` sets of 1 to 5 versions, each 1 to 4 lines of `pool`, trimmed and not empty, no two blank lines together.
    static func samples(_ count: Int, seed: UInt64) -> [[String]] {
        var random = Seeded(state: seed)
        return (0..<count).map { _ in
            (0..<Int.random(in: 1...5, using: &random)).map { _ in
                var version = ""
                while version.isEmpty {
                    let lines = (0..<Int.random(in: 1...4, using: &random)).map { _ in pool.randomElement(using: &random) ?? "" }
                    version = lines.joined(separator: "\n").replacingOccurrences(of: "\n\n\n", with: "\n\n")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                }
                return version
            }
        }
    }

    /// Versions written in their block (`Drafts.text`) are read back the same, all in, by `@question` and an AI command,
    /// through the converter (which keeps them as written) and from a saved conversation (`QuestionChat.turns`, `shown`).
    @Test func versionsWrittenAreReadBackAsTheyWere() {
        for (index, versions) in Self.samples(400, seed: 2026_12_12).enumerated() {
            let answer = Self.answers[index % Self.answers.count], text = QuestionChat.Drafts.text(answer, versions: versions)
            #expect(QuestionChat.Drafts.parse(text) == (answer, versions), "\(text.debugDescription)")
            let round = AICommand.round(question: "q", written: text, complete: true)
            #expect(round.versions == versions && round.answer == answer, "\(text.debugDescription)")
            #expect(Converter.lines(text, drafts: true) == text, "\(text.debugDescription)")
            let saved = [QuestionChat.Round(question: "first", answer: answer, versions: versions),
                         QuestionChat.Round(question: "then", answer: "Shorter:", versions: Array(versions.reversed()))]
            let (first, turns, latest) = QuestionChat.turns(saved)
            #expect(QuestionChat.shown(QuestionChat.rounds(first: first, turns: turns, latest: latest)) == saved, "\(saved)")
        }
    }

    /// A plain version is written as the model writes it; one with a line that would read otherwise goes in a code block
    /// whose fence is longer than any in it.
    @Test func onlyAVersionThatNeedsItGoesInACodeBlock() {
        #expect(QuestionChat.Drafts.text("Two:", versions: ["One", "Two"]) == "Two:\n\n```drafts\nOne\n---\nTwo\n```")
        #expect(QuestionChat.Drafts.text("", versions: ["---\ntitle: Hi\n---"]) == "```drafts\n```text\n---\ntitle: Hi\n---\n```\n```")
        #expect(QuestionChat.Drafts.text("", versions: ["A:\n```\nx\n````"]) == "```drafts\n`````text\nA:\n```\nx\n````\n`````\n```")
    }

    /// While the block streams in, `@question` offers none of its versions or all of them, never part of one (each prefix
    /// of the text read as still coming in); an AI command's versions so far are the finished ones, the last a start of
    /// its own.
    @Test func streamedInEveryPrefixReadsAsPartOfTheWhole() {
        for versions in Self.samples(120, seed: 7) {
            let text = QuestionChat.Drafts.text("Here:", versions: versions)
            let opened = text.range(of: "```drafts\n")?.upperBound ?? text.startIndex
            for end in text.indices.dropFirst() {
                let prefix = String(text[..<end])
                let question = QuestionChat.Drafts.parse(prefix, complete: false)
                #expect(question.versions.isEmpty || question.versions == versions, "\(prefix.debugDescription)")
                guard end >= opened else { continue }
                #expect(question.answer == "Here:", "\(prefix.debugDescription): \(question.answer.debugDescription)")
                let ai = AICommand.round(question: "q", written: prefix, complete: false).versions
                #expect(ai.count <= versions.count && ai.dropLast() == versions.prefix(max(0, ai.count - 1)), "\(prefix.debugDescription): \(ai)")
                if let last = ai.last { #expect(versions[ai.count - 1].hasPrefix(last), "\(prefix.debugDescription): \(last.debugDescription)") }
            }
        }
    }

    /// Versions with no block (an AI command's from a model that left it out: `AICommand.round`) coming in, read as they
    /// are and as the provider's path gives them (`Converter.lines`): the finished ones, the last a start of its own (a
    /// "---" not yet ended waits: review of #308, 5).
    @Test func versionsWithNoBlockStreamedInReadAsPartOfTheWhole() {
        for sample in Self.samples(120, seed: 308) {
            let versions = sample.filter { QuestionChat.Drafts.written($0) == $0 }  // no line that would read otherwise
            guard !versions.isEmpty else { continue }
            let text = versions.joined(separator: "\n---\n")
            for end in text.indices.dropFirst() {
                let prefix = String(text[..<end])
                for written in [prefix, Converter.lines(prefix, drafts: true, unfenced: true, complete: false)] {
                    let ai = AICommand.round(question: "q", written: written, complete: false).versions
                    #expect(ai.count <= versions.count && ai.dropLast() == versions.prefix(max(0, ai.count - 1)), "\(written.debugDescription): \(ai)")
                    if let last = ai.last { #expect(versions[ai.count - 1].hasPrefix(last), "\(written.debugDescription): \(last.debugDescription)") }
                }
            }
        }
    }

    /// Cut off at the token limit anywhere in a version after a finished one: only the finished ones are offered (a cut
    /// that leaves a line "---", of "--- not a separator", ends that version there, as the rules read it all in). All in
    /// with no closing fence (end_turn): every version is.
    @Test func cutOffAnywhereOffersOnlyTheFinishedVersions() {
        for versions in Self.samples(200, seed: 38) where versions.count > 1 {
            let written = QuestionChat.Drafts.text("", versions: versions)
            let open = String(written.dropLast(4))  // without "\n```", the block's closing fence
            #expect(DraftsParserCorpusTests.aiRound(open, stop: "end_turn").versions == versions, "\(open.debugDescription)")
            let finished = Array(versions.dropLast())
            let before = QuestionChat.Drafts.text("", versions: finished).dropLast(4) + "\n---\n"
            let last = QuestionChat.Drafts.written(versions[versions.count - 1])
            for cut in last.indices {
                let text = before + last[..<cut], partial = QuestionChat.Drafts.lines(String(last[..<cut]))
                var expected = finished
                let cutLine = partial.last?.trimmingCharacters(in: .whitespaces)
                if cutLine == QuestionChat.Drafts.separator, last == versions[versions.count - 1] {
                    let ended = QuestionChat.Drafts.trimmed(partial.dropLast()[...])
                    if !ended.isEmpty { expected.append(ended) }
                }
                #expect(DraftsParserCorpusTests.aiRound(String(text), stop: "max_tokens").versions == expected, "\(text.debugDescription)")
            }
        }
    }

    // MARK: - The provider's answer and the CLI session's

    /// The first review's finding 2 by the provider: the block never closed gives its versions, and ⇧⏎ inserts the first.
    @Test func aBlockNeverClosedFromTheProviderGivesItsVersions() async throws {
        let text = "Here are your versions:\n```drafts\nlabel: Formal\nDear Ann, the meeting moved.\n---\nlabel: Short\nMeeting moved to Friday."
        let rig = QCRig()
        QCStubProtocol.enqueue(rig.host, .answer(text))
        await rig.pick("improve")
        await rig.type("ann meeting friday")
        await rig.key(enterKey)
        await rig.key(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift))
        #expect(rig.committed == ["Dear Ann, the meeting moved."])
    }

    /// The same from the CLI's session (a later round of an AI command), its answer read as the provider's is.
    @Test func aBlockNeverClosedFromTheSessionGivesItsVersions() async throws {
        let root = TestScratch.temporary("drafts-session-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let fake = FakeClaude()
        let session = ClaudeSessionManager(launcher: fake, store: ClaudeSessionStore(directory: root.appendingPathComponent("session")),
                                           userSettings: { nil })
        defer { session.stop() }
        var settings = Config.default
        settings.provider = .apple
        settings.questionBackend = .claudeSession
        let config = settings
        let converter = Converter(loadConfig: { config }, appleModel: StubAppleModel(answer: ["unused"]), claudeSession: session)
        let turns = [Refinement.Turn(answer: ConversionResult(versions: [CandidateLine("```drafts\nHello there.\n```")]), instruction: "shorter")]
        let stream = converter.convert("hello", mode: .improve, turns: turns)
        #expect(await Timing.eventually { fake.last?.messages.count == 1 })
        let process = try #require(fake.last)
        let text = "Shorter:\n```drafts\nlabel: Short\nHi there.\n---\nlabel: Shortest\nHi."
        process.started()
        process.messageStarted()
        process.text(text)
        process.done(text)
        var last: ConversionUpdate?
        for try await update in stream { last = update }
        let written = try #require(last?.result.versions.first?.text)
        #expect(AICommand.round(question: "shorter", written: written, complete: true).versions
                == ["label: Short\nHi there.", "label: Shortest\nHi."], "\(written)")
    }
}
