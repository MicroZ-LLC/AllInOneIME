import Foundation
import Testing

/// In each case the child gets a separate temporary home, including its own DiagnosticReports directory.
struct AuditEDiagnosticsAcceptanceTests {
    typealias Child = HangDiagnosticsAcceptanceChild

    @Test func aBriefStallJustAfterAQuarterSecondPingIsLoggedAsSlow() async throws {
        let result = try await Child.run("slow")
        for index in 0..<3 {
            let lines = result.logs("brief-\(index)")
            let durations = MainThreadWatchdogAcceptanceTests.durations(in: lines)
            #expect(durations.count == 1 && durations.first.map { $0 >= 0.25 && $0 < 1 } == true, "stall \(index): \(lines)")
            #expect(!lines.contains { $0.contains("stack") }, "\(lines)")
        }
    }

    @Test func aReportFinishedAfterLaunchReachesRecentProblems() async throws {
        let result = try await Child.run("late")
        #expect(result.values["crash"] == "EXC_NEW", "\(result.values)")
    }

    @Test func anOlderReportAtLaunchDoesNotHideOneCreatedAfterLaunch() async throws {
        let result = try await Child.run("created")
        #expect(result.values["crash"] == "EXC_NEW", "\(result.values)")
    }

    @Test func anOlderReportIsKeptExactlyOnceIfNoNewReportArrives() async throws {
        let result = try await Child.run("old")
        #expect(result.values["crash"] == "EXC_OLD", "\(result.values)")
        #expect(result.values["count"] == "1", "\(result.values)")
    }

    @Test func theApplicationTerminatesOnAnExceptionInAnEvent() async throws {
        let (control, normal) = try await Child.invoke("control")
        try #require(control == 0 && normal.contains("raising in sendEvent"), "\(control): \(normal)")
        let (status, output) = try await Child.invoke("appkit")
        try #require(output.contains("raising in sendEvent"), "\(status): \(output)")
        #expect([SIGABRT, SIGTRAP, SIGILL].contains { status == 128 + $0 || status == -$0 }, "\(status): \(output)")
    }
}

extension HangDiagnosticsAcceptanceChild {
    /// Run the input method's startup up to AppKit, then substitute our own application for the IMK server.
    /// The same child on the pre-audit source runs with an empty startup and survives the exception.
    static func appStartup() throws -> String {
        let main = try String(contentsOf: repository.appendingPathComponent("Sources/AllInOneIME/main.swift"), encoding: .utf8)
        guard let server = main.range(of: "func runServer("),
              let body = main[server.upperBound...].firstIndex(of: "{"),
              let app = main[body...].range(of: "let app = NSApplication.shared") else {
            throw Failure(description: "could not isolate runServer's startup before AppKit")
        }
        return String(main[main.index(after: body)..<app.lowerBound])
    }

    /// AppKit's event loop catches this exception. Without the input method's registration it runs the next event.
    /// Exit on the fatal signal so the test doesn't leave a crash report on the machine running it.
    static let appKitSource = #"""
    @interface TestApp : NSApplication @end
    @implementation TestApp
    - (void)sendEvent:(NSEvent *)event {
        if (event.type != NSEventTypeApplicationDefined || event.subtype != 42) {
            [super sendEvent:event];
            return;
        }
        fputs("raising in sendEvent\n", stderr);
        [NSException raise:@"AIOEventException" format:@"test event"];
    }
    @end

    static void fatalSignal(int sig) { _exit(128 + sig); }
    void aio_appkit_event(void) {
        NSApplication *app = [TestApp sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyProhibited];
        signal(SIGABRT, fatalSignal);
        signal(SIGTRAP, fatalSignal);
        signal(SIGILL, fatalSignal);
        [app postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
                                        modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:42 data1:0 data2:0]
               atStart:YES];
        [NSTimer scheduledTimerWithTimeInterval:1 repeats:NO block:^(NSTimer *timer) { exit(0); }];
        [app run];
    }
    """#

    static let auditProgram = #"""
    @_silgen_name("aio_appkit_event") func appKitEvent()

    func briefStall() {
        let watchdog = HangLog.start()
        RunLoop.main.run(until: Date().addingTimeInterval(0.33))
        // Start each hold at a different point between quarter-second ticks. A single hold
        // can happen to line up with a delayed tick on a busy machine.
        var starts: [Date] = []
        for _ in 0..<3 {
            starts.append(Date())
            Thread.sleep(forTimeInterval: 0.3)
            RunLoop.main.run(until: Date().addingTimeInterval(0.11))
        }
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        for (date, line) in HangDiagnosticsChild.entries(since: starts[0]) {
            guard let index = starts.lastIndex(where: { $0 <= date }) else { continue }
            Seen.shared.entry("brief-\(index)", line, at: date.timeIntervalSince(starts[index]))
        }
        withExtendedLifetime(watchdog) {}
        Seen.shared.finish()
    }

    func lateCrash(partialAtLaunch: Bool, arrives: Bool = true) {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
        guard let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"],
              folder.path.hasPrefix(home + "/") else { exit(4) }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
            func header(_ offset: TimeInterval) -> String {
                let stamp = formatter.string(from: Date().addingTimeInterval(offset))
                return "{\"bug_type\":\"309\",\"timestamp\":\"\(stamp)\"}\n"
            }
            let old = folder.appendingPathComponent("AllInOneIME-old.ips")
            let new = folder.appendingPathComponent("AllInOneIME-new.ips")
            try (header(-60) + "{\"exception\":{\"type\":\"EXC_OLD\"}}").write(to: old, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-60)], ofItemAtPath: old.path)
            let partial = header(-1) + "{\"exception\":"
            if partialAtLaunch { try partial.write(to: new, atomically: true, encoding: .utf8) }
            let watchdog = HangLog.start()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            if arrives {
                try (partial + "{\"type\":\"EXC_NEW\"}}").write(to: new, atomically: true, encoding: .utf8)
            }
            let deadline = Date().addingTimeInterval(10)
            repeat {
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
                let crash = RecentProblems.shared.withLock { $0.problems.last { $0.kind.rawValue == "crash" }?.name }
                Seen.shared.set("crash", crash ?? "none")
                if crash == "EXC_NEW" { break }
            } while Date() < deadline
            let count = RecentProblems.shared.withLock { $0.problems.filter { $0.kind == .crash }.count }
            Seen.shared.set("count", String(count))
            withExtendedLifetime(watchdog) {}
        } catch {
            Seen.shared.set("error", String(describing: error))
        }
        Seen.shared.finish()
    }
    """#
}
