import Foundation
import Testing
@testable import AllInOneIMECore

// Reproductions for what the independent review of the 0.7.8 audit's fixes (audit A, PR #311) found in the core,
// written from the review's text by the independent test author (AGENTS.md rules 11 and 20):
//  R1. `maxTokens` in config.json is bounded only above (to Int32.max) when it is read: one of Int.min (or near it)
//      survives, and a provider's follow-up question fitted into its model's context (`QuestionChat.fit`, `providerFit`)
//      traps on `contextSize - answerRoom`. Expected: it is read bounded below too, still below 1 (Doctor's "out of
//      range") and not below Int32.min, and the follow-up is fitted without a trap.
//  R2. `SessionText.selectionNotReplaced` adds UTF-16 lengths to the selection's start unchecked: a buggy field telling a
//      selection near Int.max (a range that is itself valid) and reading back its text for any range traps on
//      `start + result.utf16.count` or `start + selection.text.utf16.count`. Expected: nil (it can't be told), no trap.
//  R3. `afterSelection` puts a result in after the selection only when it starts with the selection's very UTF-16 units;
//      one that starts with it only canonically (another normalization form) replaces it. `selectionNotReplaced` still
//      answers nil for any result that canonically `hasPrefix` the selection, so a field that didn't take such a result
//      in the selection's place is never told apart (`learnIfNotReplaced` misses it). Expected: true where the field
//      still has the selection's text where it was and not the result (nothing went in, or it went in after it), false
//      where it has the result in the selection's place.
//
// A trap ends the process where it happens, so each crash runs in a child process (Swift Testing's exit test): the test
// fails with the child's crash instead of taking the test run down, and passes once the child exits cleanly. The
// controls (ordinary values, well-formed fields) run in the test process and pass today.

struct Audit078AReviewTests {
    // MARK: - R1. A maxTokens of Int.min in config.json

    /// The config a config.json of `json` is read as (`Config.load` decodes it so).
    static func config(_ json: String) throws -> Config {
        try JSONDecoder().decode(Config.self, from: Data(json.utf8))
    }

    /// A follow-up question after two rounds, as the conversation sends it (`QuestionChat.request`), fitted into the
    /// context of the model `config` picks as `Converter` fits it (`QuestionChat.fit`).
    static func fittedFollowUp(_ config: Config) -> (request: ConverseRequest, shortened: Bool) {
        let rounds = [QuestionChat.Round(question: "What is a monad?", answer: "A way to chain computations."),
                      QuestionChat.Round(question: "An example?", answer: "Optional chaining in Swift.")]
        let request = QuestionChat.request(rounds, question: "And in Haskell?", config: config)
        let model = config.settings(for: config.provider)
        return QuestionChat.fit(request, provider: config.provider, model: model.model ?? config.modelId, baseURL: model.baseURL,
                                appleContextSize: 0, maxTokens: request.inferenceConfig.maxTokens ?? config.maxTokens)
    }

    /// R1. A config.json whose `maxTokens` is Int.min, or near it, and a provider's model (Claude API, OpenAI): a follow-up
    /// question is fitted into the model's context and asked last, without a trap. (Fails today: the child dies of an
    /// arithmetic overflow, `contextSize - answerRoom` in `QuestionChat.fitting`, the answer's room being `maxTokens`.)
    @Test(arguments: ["anthropic", "openai"], ["-9223372036854775808", "-9223372036854775000"])
    func aMaxTokensNearIntMinDoesntCrashAFollowUpQuestion(_ provider: String, _ maxTokens: String) async {
        await #expect(processExitsWith: .success, "a \(provider) follow-up with \"maxTokens\": \(maxTokens)") { [provider, maxTokens] in
            let config = try Self.config(#"{"provider": "\#(provider)", "maxTokens": \#(maxTokens)}"#)
            let fitted = Self.fittedFollowUp(config)
            let last = fitted.request.messages.last.map { $0.content.map(\.text).joined() }
            exit(last?.contains("And in Haskell?") == true ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// R1, as it is read: a `maxTokens` of Int.min is still below 1 (Doctor says a model setting is out of range), and not
    /// below Int32.min. (Fails today: it is read as it is, Int.min.)
    @Test func aMaxTokensOfIntMinIsReadBoundedAndStillOutOfRange() throws {
        let json = #"{"provider": "anthropic", "maxTokens": -9223372036854775808}"#
        let config = try Self.config(json)
        #expect(config.maxTokens < 1, "still out of range: \(config.maxTokens)")
        #expect(config.maxTokens >= Int(Int32.min), "not below Int32.min: \(config.maxTokens)")
        let findings = Doctor.configFindings(data: Data(json.utf8), error: nil, config: config, language: "en")
        #expect(findings.contains { $0.status == .problem && $0.title.contains("out of range") }, "\(findings.map(\.title))")
    }

    /// The control (passes today): an ordinary `maxTokens` is read as it is, isn't out of range, and a short follow-up
    /// goes whole.
    @Test func anOrdinaryMaxTokensIsReadUnchanged() throws {
        let json = #"{"provider": "anthropic", "maxTokens": 4096}"#
        let config = try Self.config(json)
        #expect(config.maxTokens == 4096)
        let findings = Doctor.configFindings(data: Data(json.utf8), error: nil, config: config, language: "en")
        #expect(!findings.contains { $0.title.contains("out of range") }, "\(findings.map(\.title))")
        let fitted = Self.fittedFollowUp(config)
        #expect(!fitted.shortened && fitted.request.messages.count == 5)
    }

    // MARK: - R2. A selection near Int.max

    /// A selection as a buggy field tells it: at `location`, one UTF-16 unit long, its text `selected` (whatever it read
    /// back), replaced by `result`.
    struct Told: Sendable, CustomTestStringConvertible {
        let name: String
        let location: Int
        let selected: String
        let result: String
        var testDescription: String { name }

        init(_ name: String, _ location: Int, _ selected: String, _ result: String) {
            (self.name, self.location, self.selected, self.result) = (name, location, selected, result)
        }
    }

    static let nearIntMax: [Told] = [
        Told("a result longer than the room before Int.max", Int.max - 2, "x", "abc"),
        Told("a selection's text longer than the room before Int.max", Int.max - 1, "hello", "abc"),
    ]

    /// R2. A field that tells a selection near Int.max and reads back its text for any range: whether it took the result
    /// can't be told (nil), never a trap. (Fails today: the child dies of an arithmetic overflow, `start +
    /// result.utf16.count` for the first, `start + selection.text.utf16.count` for the second.)
    @Test(arguments: nearIntMax)
    func aSelectionNearIntMaxCantBeToldApart(_ told: Told) async {
        let (location, selected, result) = (told.location, told.selected, told.result)
        await #expect(processExitsWith: .success, "whether \(told.name) was taken") {
            [location = location as Int, selected = selected as String, result = result as String] in
            let selection = Composer.Selection(text: selected, range: location..<location + 1)
            let answer = SessionText.selectionNotReplaced(selection, by: result) { _ in selected }
            exit(answer == nil ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// The control (passes today): a field with room, read as it tells its text, is told apart as before.
    @Test func aWellFormedFieldIsToldApartAsBefore() {
        let selection = Composer.Selection(text: "world", range: 6..<11)
        #expect(SessionText.selectionNotReplaced(selection, by: "there", read: Self.read("hello there")) == false, "taken")
        #expect(SessionText.selectionNotReplaced(selection, by: "there", read: Self.read("hello worldthere")) == true, "after it")
        #expect(SessionText.selectionNotReplaced(selection, by: "there", read: Self.read("hello world")) == true, "nothing went in")
        #expect(SessionText.selectionNotReplaced(selection, by: "there") { _ in nil } == nil, "the field doesn't say")
    }

    // MARK: - R3. A result that starts with the selection only canonically

    /// A field's text, `document`, read in a UTF-16 range; nil past its end.
    static func read(_ document: String) -> (Range<Int>) -> String? {
        { range in
            let text = document as NSString
            guard range.upperBound <= text.length else { return nil }
            return text.substring(with: NSRange(location: range.lowerBound, length: range.count))
        }
    }

    /// A selection and a result that starts with it in another normalization form.
    struct Mixed: Sendable, CustomTestStringConvertible {
        let name: String
        let selected: String
        let result: String
        var testDescription: String { name }

        init(_ name: String, _ selected: String, _ result: String) {
            (self.name, self.selected, self.result) = (name, selected, result)
        }
    }

    static let mixed: [Mixed] = [
        Mixed("an NFC selection, an NFD result", "caf\u{E9}", "cafe\u{301} au lait"),
        Mixed("an NFD selection, an NFC result", "cafe\u{301}", "caf\u{E9} au lait"),
        Mixed("NFC Hangul selected, NFD Hangul in the result", "한국", "한국어".decomposedStringWithCanonicalMapping),
        Mixed("NFD Hangul selected, NFC Hangul in the result", "한국".decomposedStringWithCanonicalMapping, "한국어"),
    ]

    /// R3. A result that starts with the selection only canonically replaces it (`afterSelection` is nil); a field whose
    /// text still has the selection where it was and not the result there (nothing went in, or the result went in after
    /// the selection) didn't take it in its place: true; one with the result in the selection's place did: false. (Fails
    /// today: nil for each, the result's canonical `hasPrefix` taken for one that goes in after the selection.)
    @Test(arguments: mixed)
    func aResultThatStartsWithTheSelectionOnlyCanonicallyIsToldApart(_ pair: Mixed) throws {
        let (selected, result) = (pair.selected, pair.result)
        let selection = Composer.Selection(text: selected, range: 6..<6 + selected.utf16.count)
        // The premise: canonically it starts with the selection, in its units it doesn't, and so it replaces it.
        try #require(result.hasPrefix(selected) && !result.utf16.starts(with: selected.utf16))
        try #require(SessionText.afterSelection(result, selection) == nil)
        let more = ", and then some more"
        #expect(SessionText.selectionNotReplaced(selection, by: result, read: Self.read("hello " + selected + more)) == true,
                "nothing went in")
        #expect(SessionText.selectionNotReplaced(selection, by: result, read: Self.read("hello " + selected + result + more)) == true,
                "the result went in after the selection")
        #expect(SessionText.selectionNotReplaced(selection, by: result, read: Self.read("hello " + result + more)) == false,
                "the result in the selection's place")
    }

    /// The control (passes today): a result that starts with the selection in its very units goes in after it
    /// (`afterSelection`), so there is nothing to tell apart: nil, in either form; the very same text: nil.
    @Test func aResultThatStartsWithTheSelectionsVeryUnitsIsNotToldApart() {
        let more = ", and then some more"
        for selected in ["caf\u{E9}", "cafe\u{301}"] {
            let selection = Composer.Selection(text: selected, range: 6..<6 + selected.utf16.count)
            let result = selected + " au lait"
            #expect(SessionText.afterSelection(result, selection)?.text == " au lait")
            for document in ["hello " + selected + more, "hello " + selected + " au lait" + more] {
                #expect(SessionText.selectionNotReplaced(selection, by: result, read: Self.read(document)) == nil, "\(document)")
            }
            #expect(SessionText.selectionNotReplaced(selection, by: selected, read: Self.read("hello " + selected + more)) == nil,
                    "the same text")
        }
    }
}
