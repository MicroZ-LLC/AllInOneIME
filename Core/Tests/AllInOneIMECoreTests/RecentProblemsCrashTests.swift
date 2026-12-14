import Foundation
import Testing
import AllInOneIMECore

/// Audit E (0.7.8, after the input method froze its owner's Mac on 2026-12-13): a crash (the newest crash report macOS
/// wrote for the input method, read at launch) is one of `@reportissue`'s recent problems, counted and listed as a hang
/// and an exception are.
struct RecentProblemsCrashTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func aCrashIsAKindOfItsOwn() {
        #expect(RecentProblems.Kind.crash.rawValue == "crash")
    }

    @Test func aCrashIsCountedAndListedWithItsNameAndOwnFrames() {
        var problems = RecentProblems()
        problems.record(.crash, name: "EXC_CRASH:SIGABRT",
                        stack: ["libsystem_kernel.dylib __pthread_kill + 8", "AllInOneIME + 0x1234", "AllInOneIME Foo.bar + 4"],
                        at: Self.now.addingTimeInterval(-300))
        #expect(problems.lines(now: Self.now) == ["Recent problems (24 h): 1 crash", "crash EXC_CRASH:SIGABRT 5 min ago: Foo.bar"])
    }

    @Test func aHangAnExceptionAndACrashAreEachCounted() {
        var problems = RecentProblems()
        problems.record(.hang, stack: ["AllInOneIME $s11AllInOneIME4waityyF + 8"], at: Self.now.addingTimeInterval(-2.5 * 3600))
        problems.record(.exception, name: "NSInvalidArgumentException", stack: [], at: Self.now.addingTimeInterval(-600))
        problems.record(.crash, name: "EXC_CRASH:SIGABRT", stack: ["AllInOneIME Foo.bar + 4"], at: Self.now.addingTimeInterval(-300))
        #expect(problems.lines(now: Self.now) == ["Recent problems (24 h): 1 hang, 1 exception, 1 crash",
                                                  "crash EXC_CRASH:SIGABRT 5 min ago: Foo.bar",
                                                  "exception NSInvalidArgumentException 10 min ago",
                                                  "hang 2.5 h ago: $s11AllInOneIME4waityyF"])
    }

    @Test func aHangAndACrashWithoutAnException() {
        var problems = RecentProblems()
        problems.record(.crash, name: "EXC_BAD_ACCESS:SIGSEGV", stack: [], at: Self.now.addingTimeInterval(-7200))
        problems.record(.hang, stack: [], at: Self.now.addingTimeInterval(-60))
        #expect(problems.lines(now: Self.now).first == "Recent problems (24 h): 1 hang, 1 crash")
    }

    @Test func twoCrashesAreCrashes() {
        var problems = RecentProblems()
        problems.record(.crash, name: "EXC_CRASH:SIGABRT", stack: [], at: Self.now.addingTimeInterval(-1800))
        problems.record(.crash, name: "EXC_BAD_ACCESS:SIGSEGV", stack: [], at: Self.now.addingTimeInterval(-120))
        #expect(problems.lines(now: Self.now) == ["Recent problems (24 h): 2 crashes", "crash EXC_BAD_ACCESS:SIGSEGV 2 min ago",
                                                  "crash EXC_CRASH:SIGABRT 30 min ago"])
    }

    @Test func aCrashOlderThanADayIsNotListed() {
        var problems = RecentProblems()
        problems.record(.crash, name: "EXC_CRASH:SIGABRT", stack: ["AllInOneIME Foo.bar + 4"],
                        at: Self.now.addingTimeInterval(-25 * 3600))
        #expect(problems.lines(now: Self.now).isEmpty)
        problems.record(.hang, stack: [], at: Self.now.addingTimeInterval(-60))
        #expect(problems.lines(now: Self.now) == ["Recent problems (24 h): 1 hang", "hang 1 min ago"])
    }
}
