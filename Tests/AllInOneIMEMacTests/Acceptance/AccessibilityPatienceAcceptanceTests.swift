import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

private final class AppThatStarts {
    typealias Answer = (error: AXError, value: String?)

    static let start: TimeInterval = 5_000
    static let notYet: Answer = (.cannotComplete, nil)
    static let field: Answer = (.success, "the field")
    static let tooLate: Answer = (.success, "asked once too often")

    private let answers: [Answer]
    var secondsToAnswer: TimeInterval = 0
    var sleepsTimesAsLong = 1.0
    private(set) var time = start
    private(set) var questions: [TimeInterval] = []
    private(set) var waits: [TimeInterval] = []

    init(_ answers: Answer...) { self.answers = answers }

    init(unanswered: Int, then last: Answer) { answers = Array(repeating: Self.notYet, count: unanswered) + [last] }

    func ask(for seconds: TimeInterval) -> String? {
        let deadline = Self.start + seconds
        return AccessibilityPatience.ask(by: deadline, now: { self.time }, wait: { self.sleep($0) }, { self.answer(by: deadline) })
    }

    var used: TimeInterval { time - Self.start }
    var pauses: [TimeInterval] { zip(questions, questions.dropFirst()).map { $1 - $0 } }

    private func sleep(_ seconds: TimeInterval) {
        waits.append(seconds)
        time += seconds * sleepsTimesAsLong
    }

    private func answer(by deadline: TimeInterval) -> Answer {
        questions.append(time)
        time += min(secondsToAnswer, max(0, deadline - time))
        guard questions.count < 1_000 else { return (.failure, nil) }
        return answers[min(questions.count, answers.count) - 1]
    }
}

struct AccessibilityPatienceAcceptanceTests {
    private static let step: TimeInterval = 0.1, tiny: TimeInterval = 0.000_001
    static let otherErrors: [AXError] = [
        .noValue, .apiDisabled, .invalidUIElement, .failure, .illegalArgument, .attributeUnsupported, .notImplemented,
        .actionUnsupported, .notificationUnsupported, .parameterizedAttributeUnsupported, .notEnoughPrecision, .invalidUIElementObserver,
    ]

    @Test func anAnswerToTheFirstQuestionIsTakenAtOnceAndNothingWaits() {
        let app = AppThatStarts(AppThatStarts.field, AppThatStarts.tooLate)
        #expect(app.ask(for: 3) == "the field")
        #expect(app.questions.count == 1)
        #expect(app.waits.isEmpty)
        #expect(app.used == 0)
    }

    @Test(arguments: [1, 2, 5, 20, 29])
    func anAppThatCanNotAnswerYetIsAskedAgainEveryTenthOfASecondUntilItAnswers(unanswered: Int) {
        let app = AppThatStarts(unanswered: unanswered, then: AppThatStarts.field)
        #expect(app.ask(for: 3) == "the field")
        #expect(app.questions.count == unanswered + 1)
        #expect(app.pauses.allSatisfy { abs($0 - Self.step) < Self.tiny }, "\(app.pauses)")
        #expect(abs(app.used - Double(unanswered) * Self.step) < Self.tiny, "the answer is taken when it comes, not later")
    }

    @Test(arguments: otherErrors)
    func anyOtherErrorIsNotAskedAgain(error: AXError) {
        let app = AppThatStarts((error, nil), AppThatStarts.tooLate)
        #expect(app.ask(for: 3) == nil)
        #expect(app.questions.count == 1)
        #expect(app.waits.isEmpty)
    }

    @Test(arguments: otherErrors)
    func anyOtherErrorAfterAWaitEndsTheAsking(error: AXError) {
        let app = AppThatStarts(AppThatStarts.notYet, AppThatStarts.notYet, (error, nil), AppThatStarts.tooLate)
        #expect(app.ask(for: 3) == nil)
        #expect(app.questions.count == 3)
        #expect(app.waits.count == 2)
    }

    @Test func anAnswerThatThereIsNothingIsAnAnswer() {
        let app = AppThatStarts((.success, nil), AppThatStarts.tooLate)
        #expect(app.ask(for: 3) == nil)
        #expect(app.questions.count == 1)
        #expect(app.waits.isEmpty)
    }

    @Test(arguments: [0.04, 0.1, 0.25, 1, 2.97, 3])
    func anAppThatNeverAnswersIsAskedUntilTheDeadlineAndThenLeft(seconds: TimeInterval) throws {
        let app = AppThatStarts(AppThatStarts.notYet)
        #expect(app.ask(for: seconds) == nil)
        let last = try #require(app.questions.last) - AppThatStarts.start
        #expect(last >= seconds - Self.step - Self.tiny, "asked for the last time \(last) s after the start")
        #expect(app.used <= seconds + Self.step + Self.tiny)
    }

    @Test(arguments: [0.02, 0.1, 0.25, 0.7])
    func theTimeThatTheQuestionsTakeCounts(each: TimeInterval) {
        let app = AppThatStarts(AppThatStarts.notYet)
        app.secondsToAnswer = each
        #expect(app.ask(for: 3) == nil)
        #expect(app.used <= 3 + Self.step + Self.tiny)
        #expect(app.questions.count > 3)
    }

    @Test func aWaitThatTakesLongerThanAskedIsSeenOnTheClock() {
        let app = AppThatStarts(AppThatStarts.notYet)
        app.sleepsTimesAsLong = 4
        #expect(app.ask(for: 3) == nil)
        #expect(app.used <= 3 + 4 * Self.step + Self.tiny)
    }

    @Test(arguments: [0, -0.001, -0.1, -1, -5_000])
    func aDeadlineThatIsPastAsksOnceAtMostAndWaitsForNothing(seconds: TimeInterval) {
        let app = AppThatStarts(AppThatStarts.notYet, AppThatStarts.tooLate)
        #expect(app.ask(for: seconds) == nil)
        #expect(app.questions.count <= 1)
        #expect(app.waits.isEmpty)
    }
}
