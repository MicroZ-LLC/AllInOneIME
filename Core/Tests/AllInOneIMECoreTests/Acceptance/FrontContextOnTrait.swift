import Testing
@testable import AllInOneIMECore

/// The window in front switched on for the acceptance tests of the feature itself (it stays in the code for 0.7.8,
/// shipped off: `Features.frontContext`). A recursive suite trait is applied to each test function, so it is a test
/// trait too; it scopes each test case with the task-local `Features.frontContextInTests`, which the session's tasks
/// inherit. Nothing a test asserts is changed by it.
struct FrontContextOn: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func scopeProvider(for test: Test, testCase: Test.Case?) -> FrontContextOn? {
        testCase == nil ? nil : self
    }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        try await Features.$frontContextInTests.withValue(true) { try await function() }
    }
}
