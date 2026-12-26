import Testing

struct PackSwitchClockTests {
    @Test func aSleepCancelledBeforeItBeginsHoldsNothingUp() throws {
        let report = try PackSwitchChild.run("sleep-cancelled-first")
        #expect(report["ended"] == "cancelled", "\(report)")
        #expect(report["tasksWoken"] == "0", "the clock counts a task that does not sleep: \(report)")
    }

    @Test func aTaskThatOnlySleepsIsAwakeAtItsTimeAndHoldsNothingUp() throws {
        let report = try PackSwitchChild.run("sleep-and-no-more")
        #expect(report["tooEarly"] == "0", "\(report)")
        #expect(report["tooLate"] == "0", "the clock went on before the task it woke: \(report)")
    }

    @Test func sleepsCancelledWhileTheyBeginOrWakeHoldNothingUp() throws {
        let report = try PackSwitchChild.run("sleeps-cancelled-at-any-moment")
        #expect(report["ended"] == "3200", "\(report)")
    }

    static let scenes = (name: "Sleeps", swift: #"""
    import Foundation

    @MainActor
    enum Sleeps {
        static let all: [String: Scene] = [
            "sleep-cancelled-first": cancelledFirst,
            "sleep-and-no-more": onlySleeps,
            "sleeps-cancelled-at-any-moment": cancelledAtAnyMoment,
        ]
        private static var awake = false

        private static func cancelledFirst() async throws {
            func sleepCancelledFirst() async -> String {
                let sleeper = Task {
                    withUnsafeCurrentTask { $0?.cancel() }
                    try await Task.sleep(for: .seconds(5), tolerance: .zero)
                }
                guard case let .failure(error) = await sleeper.result else { return "slept" }
                return error is CancellationError ? "cancelled" : "\(error)"
            }
            report("ended", await sleepCancelledFirst())
            report("tasksWoken", ChildClock.shared.advance(by: 10))
            _ = await sleepCancelledFirst()
            try await Stage.pass(10)
        }

        private static func onlySleeps() async throws {
            var (tooEarly, tooLate) = (0, 0)
            for _ in 0..<100 {
                awake = false
                Task {
                    try? await Task.sleep(for: .seconds(5), tolerance: .zero)
                    awake = true
                }
                try await Stage.calm()
                try await Stage.pass(4)
                if awake { tooEarly += 1 }
                try await Stage.pass(1)
                if !awake { tooLate += 1 }
            }
            report("tooEarly", tooEarly)
            report("tooLate", tooLate)
        }

        private static func cancelledAtAnyMoment() async throws {
            var ended = 0
            for round in 0..<200 {
                let sleepers = (0..<16).map { _ in
                    Task.detached { try? await Task.sleep(for: .seconds(5), tolerance: .zero) }
                }
                if round % 2 == 0 { try await Stage.calm() }
                let cancels = Task.detached {
                    for sleeper in sleepers {
                        sleeper.cancel()
                        await Task.yield()
                    }
                }
                try await Stage.pass(10)
                await cancels.value
                for sleeper in sleepers {
                    _ = await sleeper.value
                    ended += 1
                }
            }
            report("ended", ended)
        }
    }
    """#)
}
