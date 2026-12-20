import Foundation
import Testing

struct ExceptionLogAcceptanceTests {
    typealias Child = HangDiagnosticsAcceptanceChild

    @Test func aSwallowedExceptionIsLoggedAsItIsRaisedWithItsThreadAndStack() async throws {
        let outcome = try await Child.run("swallowed")
        #expect(outcome.values["caughtOnThread"] == "1" && outcome.values["caughtOnMain"] == "1",
                "the exceptions weren't raised and caught as set up: \(outcome.values)")

        let onThread = outcome.records(named: Child.onThread)
        #expect(onThread.count == 1, "logs of the exception swallowed on a thread: \(onThread.count)")
        let raised = try #require(onThread.first)
        #expect(raised.thread.contains(Child.threadName), "the raising thread is told as \"\(raised.thread)\"")
        #expect(!raised.onMain && !raised.uncaught)
        #expect(raised.reason == "raised on a thread of its own")
        #expect(raised.stack.contains { $0.contains(Child.raiser) },
                "the stack it was raised from doesn't name \(Child.raiser): \(raised.stack)")

        let onMain = try #require(outcome.records(named: Child.onMain).first, "the one raised on the main thread wasn't logged")
        #expect(onMain.onMain && !onMain.uncaught, "\(onMain)")
        #expect(!onMain.thread.isEmpty)

        let expected = ["reported \(Child.onThread)", "caught", "reported \(Child.onMain)", "caught"]
        #expect(outcome.events == expected, "the order of the logs and the catches")
    }

    @Test func atMostFiveLogsOfOneExceptionNameARun() async throws {
        let outcome = try await Child.run("limit")
        #expect(outcome.records(named: Child.repeated).count == 5,
                "six raised with one name, logged: \(outcome.records(named: Child.repeated).count)")
        #expect(outcome.records(named: Child.other).count == 1, "another name after the limit of the first is still logged")
    }

    @Test func theReasonIsCutTo200Characters() async throws {
        let outcome = try await Child.run("reasons")
        let long = try #require(outcome.records(named: Child.longReason).first)
        #expect(long.reason == String(String(repeating: "0123456789", count: 50).prefix(200)),
                "a reason of 500 characters logged as \(long.reason.count): \(long.reason)")
        let wide = try #require(outcome.records(named: Child.wideReason).first)
        #expect(wide.reason == String(repeating: "中", count: 200), "300 Chinese characters logged as \(wide.reason.count)")
        let short = try #require(outcome.records(named: Child.shortReason).first)
        #expect(short.reason == "a short reason")
    }

    @Test func anEarlierUncaughtExceptionHandlerIsStillCalled() async throws {
        let outcome = try await Child.run("chain")
        let earlier = outcome.events.filter { $0.hasPrefix("earlier handler ") }
        #expect(earlier == ["earlier handler \(Child.uncaught)"], "the handler set before the log was called: \(earlier)")
        let logged = outcome.records(named: Child.uncaught).filter(\.uncaught)
        #expect(logged.count == 1, "the uncaught exception logged as uncaught: \(outcome.records(named: Child.uncaught))")
    }
}

struct HangLogAcceptanceTests {
    typealias Child = HangDiagnosticsAcceptanceChild

    @Test func theInputMethodStartsTheHangLogWhenItStarts() throws {
        let main = try String(contentsOf: Child.repository.appendingPathComponent("Sources/AllInOneIME/main.swift"),
                              encoding: .utf8)
        let calls = main.split(separator: "\n").filter { line in
            !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") && line.contains("HangLog.start()")
        }
        #expect(!calls.isEmpty, "main.swift doesn't call HangLog.start()")
    }

    @Test func hangLogStartLogsSwallowedExceptionsAndStallsOfTheMainThread() async throws {
        let outcome = try await Child.run("hanglog", timeout: 240)
        let before = outcome.logs("before"), held = outcome.logs("held"), after = outcome.logs("after")
        let summary = outcome.logs.map { "[\($0.phase) \(String(format: "%.2f", $0.at))] \($0.message)" }
            .joined(separator: "\n") + "\n\(outcome.values)"

        let exception = before.filter { $0.contains(Child.hangException) }
        #expect(exception.count == 1, "the swallowed exception's logs:\n\(summary)")
        #expect(exception.first?.contains(Child.hangThread) == true, "its thread isn't named:\n\(summary)")
        #expect(before.contains { $0.contains(Child.raiser) }, "its stack isn't logged:\n\(summary)")
        let typed = try #require(outcome.values["typed"])
        if outcome.values["controlVisible"] == "false" {
            #expect(!outcome.logs.contains { $0.message.contains(typed) }, "what was typed is in the log:\n\(summary)")
        } else {
            print("HangLogAcceptanceTests: private values show in this Mac's log; the typed-text check was skipped")
        }

        #expect(outcome.values["stallSeen"] == "true", "no stall logged with the main thread held for 3 s:\n\(summary)")
        let stalls = MainThreadWatchdogAcceptanceTests.durations(in: held)
        #expect(stalls.count == 1, "stall events while the main thread was held: \(stalls)\n\(summary)")
        let stall = try #require(stalls.first)
        #expect(stall >= 1 && stall < 2, "first stall reported as \(stall) s")
        let firstHeld = try #require(outcome.logs.first { $0.phase == "held" })
        #expect(firstHeld.at >= 0.9 && firstHeld.at < 2, "logged \(firstHeld.at) s after the main thread was held")
        #expect(held.joined(separator: "\n").contains("semaphore"),
                "the main thread's stack (held on a semaphore) isn't logged with the stall:\n\(summary)")

        #expect(outcome.values["mainWentOn"] == "true", "the main thread didn't go on once let go")
        #expect(outcome.values["endSeen"] == "true", "no end of the stall logged:\n\(summary)")
        let ends = MainThreadWatchdogAcceptanceTests.durations(in: after)
        #expect(ends.count == 1, "the stall's ends logged: \(ends)\n\(summary)")
        #expect((ends.first ?? 0) >= stall, "the stall's end says \(ends) s, less than the stall told (\(stall) s)")
    }
}
