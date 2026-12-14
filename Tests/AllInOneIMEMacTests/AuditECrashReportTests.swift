import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

/// Audit E (0.7.8, after the input method froze its owner's Mac on 2026-12-13): the newest crash report macOS wrote for
/// the input method (an .ips file) read at launch into `RecentProblems`, so `@reportissue` includes it: when, what, and
/// the input method's own frames, never the report's free text (`CrashReports`); and (the owner's decision) an
/// Objective-C exception AppKit catches crashes the process with a report (`NSApplicationCrashOnExceptions`) instead of
/// letting it run on with locks held (`ExceptionLog.crashOnExceptions`).
struct AuditECrashReportTests {
    /// What an exception's reason in the report's application-specific information says: never in what is read.
    static let secretReason = "the words the user typed 4711"

    /// A crash report as macOS writes it (bug type 309): a JSON header on the first line, then the report, one JSON
    /// object over many lines. The faulting thread is `faulting` (the third), after the main thread and another.
    static func report(bugType: String = "309", timestamp: String = "2026-12-13 10:12:13.00 +0800",
                       exception: String = #"{"codes":"0x0000000000000000, 0x0000000000000000","rawCodes":[0,0],"type":"EXC_CRASH","signal":"SIGABRT"}"#,
                       lastExceptionBacktrace: String? = nil) -> String {
        let header = #"{"app_name":"AllInOneIME","timestamp":"\#(timestamp)","app_version":"0.7.8","slice_uuid":"00000000-0000-4000-8000-000000000001","build_version":"78","platform":1,"bundleID":"com.allinoneime.inputmethod.AllInOneIME","share_with_app_devs":0,"is_first_party":0,"bug_type":"\#(bugType)","os_version":"macOS 27.2 (27C10)","roots_installed":0,"name":"AllInOneIME","incident_id":"00000000-0000-4000-8000-000000000002"}"#
        let backtrace = lastExceptionBacktrace.map { "  \"lastExceptionBacktrace\" : \($0),\n" } ?? ""
        let body = #"""
        {
          "uptime" : 86000,
          "procRole" : "Background",
          "version" : 2,
          "userID" : 501,
          "deployVersion" : 210,
          "modelCode" : "Mac16,10",
          "coalitionID" : 1001,
          "osVersion" : {
            "train" : "macOS 27.2",
            "build" : "27C10",
            "releaseType" : "User"
          },
          "captureTime" : "2026-12-13 10:12:12.9612 +0800",
          "codeSigningMonitor" : 2,
          "incident" : "00000000-0000-4000-8000-000000000002",
          "pid" : 4242,
          "translated" : false,
          "cpuType" : "ARM-64",
          "procLaunch" : "2026-12-12 09:00:00.0000 +0800",
          "procStartAbsTime" : 1000000,
          "procExitAbsTime" : 2000000,
          "procName" : "AllInOneIME",
          "procPath" : "\/Library\/Input Methods\/AllInOneIME.app\/Contents\/MacOS\/AllInOneIME",
          "bundleInfo" : {"CFBundleShortVersionString":"0.7.8","CFBundleVersion":"78","CFBundleIdentifier":"com.allinoneime.inputmethod.AllInOneIME"},
          "parentProc" : "launchd",
          "parentPid" : 1,
          "exception" : \#(exception),
          "termination" : {"flags":0,"code":6,"namespace":"SIGNAL","indicator":"Abort trap: 6","byProc":"AllInOneIME","byPid":4242},
          "asi" : {"libsystem_c.dylib":["abort() called"],"CoreFoundation":["*** Terminating app due to uncaught exception 'NSInternalInconsistencyException', reason: '\#(secretReason)'"]},
        \#(backtrace)  "faultingThread" : 2,
          "threads" : [{"id":1001,"queue":"com.apple.main-thread","frames":[{"imageOffset":3204,"symbol":"mach_msg2_trap","symbolLocation":8,"imageIndex":1},{"imageOffset":204800,"symbol":"-[NSApplication run]","symbolLocation":480,"imageIndex":4},{"imageOffset":8192,"symbol":"runServer(showSettings:showStart:)","symbolLocation":96,"imageIndex":0}]},{"id":1002,"name":"com.apple.NSEventThread","frames":[{"imageOffset":3204,"symbol":"mach_msg2_trap","symbolLocation":8,"imageIndex":1}]},{"triggered":true,"id":1003,"name":"com.allinoneime.key-tap","threadState":{"x":[{"value":0},{"value":0}],"fp":{"value":6100000000},"lr":{"value":6000000100},"sp":{"value":6100000000},"pc":{"value":6000000000,"matchesCrashFrame":1},"cpsr":{"value":1073741824},"esr":{"value":1442840704,"description":" Address size fault"},"far":{"value":0}},"frames":[{"imageOffset":37612,"symbol":"__pthread_kill","symbolLocation":8,"imageIndex":1},{"imageOffset":27760,"symbol":"pthread_kill","symbolLocation":296,"imageIndex":2},{"imageOffset":494320,"symbol":"abort","symbolLocation":124,"imageIndex":3},{"imageOffset":4660,"imageIndex":0},{"imageOffset":81920,"symbol":"closure #1 in KeyGuard.makeTap()","symbolLocation":52,"imageIndex":0},{"imageOffset":90112,"symbol":"@objc AllInOneIMEInputController.handle(_:client:)","symbolLocation":120,"imageIndex":0},{"imageOffset":28672,"symbol":"_pthread_start","symbolLocation":136,"imageIndex":2}]}],
          "usedImages" : [
          {"source":"P","arch":"arm64","base":4294967296,"CFBundleShortVersionString":"0.7.8","CFBundleIdentifier":"com.allinoneime.inputmethod.AllInOneIME","size":5000000,"uuid":"00000000-0000-4000-8000-000000000003","path":"\/Library\/Input Methods\/AllInOneIME.app\/Contents\/MacOS\/AllInOneIME","name":"AllInOneIME","CFBundleVersion":"78"},
          {"source":"P","arch":"arm64e","base":6442450944,"size":245000,"uuid":"00000000-0000-4000-8000-000000000004","path":"\/usr\/lib\/system\/libsystem_kernel.dylib","name":"libsystem_kernel.dylib"},
          {"source":"P","arch":"arm64e","base":6443450944,"size":53000,"uuid":"00000000-0000-4000-8000-000000000005","path":"\/usr\/lib\/system\/libsystem_pthread.dylib","name":"libsystem_pthread.dylib"},
          {"source":"P","arch":"arm64e","base":6444450944,"size":525000,"uuid":"00000000-0000-4000-8000-000000000006","path":"\/usr\/lib\/system\/libsystem_c.dylib","name":"libsystem_c.dylib"},
          {"source":"P","arch":"arm64e","base":6445450944,"CFBundleShortVersionString":"6.9","CFBundleIdentifier":"com.apple.AppKit","size":21000000,"uuid":"00000000-0000-4000-8000-000000000007","path":"\/System\/Library\/Frameworks\/AppKit.framework\/Versions\/C\/AppKit","name":"AppKit","CFBundleVersion":"2700"},
          {"source":"P","arch":"arm64e","base":6465450944,"CFBundleShortVersionString":"6.9","CFBundleIdentifier":"com.apple.CoreFoundation","size":5000000,"uuid":"00000000-0000-4000-8000-000000000008","path":"\/System\/Library\/Frameworks\/CoreFoundation.framework\/Versions\/A\/CoreFoundation","name":"CoreFoundation","CFBundleVersion":"3000"},
          {"source":"P","arch":"arm64e","base":6475450944,"size":290000,"uuid":"00000000-0000-4000-8000-000000000009","path":"\/usr\/lib\/libobjc.A.dylib","name":"libobjc.A.dylib"},
          {"size":0,"source":"A","base":0,"uuid":"00000000-0000-0000-0000-000000000000"}
        ],
          "sharedCache" : {"base":6440000000,"size":4000000000,"uuid":"00000000-0000-4000-8000-00000000000a"},
          "vmSummary" : "ReadOnly portion of Libraries: Total=1.0G resident=0K(0%) swapped_out_or_unallocated=1.0G(100%)",
          "legacyInfo" : {"threadTriggered":{"name":"com.allinoneime.key-tap"}},
          "logWritingSignature" : "0000000000000000000000000000000000000000",
          "trialInfo" : {"rollouts":[],"experiments":[]}
        }
        """#
        return header + "\n" + body
    }

    /// The faulting thread's frames, top first, as `stack` has them.
    static let faultingStack = [
        "libsystem_kernel.dylib __pthread_kill + 8",
        "libsystem_pthread.dylib pthread_kill + 296",
        "libsystem_c.dylib abort + 124",
        "AllInOneIME + 0x1234",
        "AllInOneIME KeyGuard.makeTap + 52",
        "AllInOneIME AllInOneIMEInputController.handle + 120",
        "libsystem_pthread.dylib _pthread_start + 136",
    ]

    // MARK: - A report read

    @Test func aCrashReportIsItsTimeNameAndStack() throws {
        let report = try #require(CrashReports.parse(Self.report()), "the report isn't read")
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try #require(TimeZone(identifier: "UTC"))
        let time = try #require(utc.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 2, minute: 12, second: 13)))
        #expect(abs(report.time.timeIntervalSince(time)) < 0.01, "\(report.time), not the header's 2026-12-13 10:12:13 +0800")
        #expect(report.name == "EXC_CRASH:SIGABRT")
        #expect(report.stack == Self.faultingStack, "\(report.stack)")
        #expect(RecentProblems.ownFrames(report.stack) == ["KeyGuard.makeTap", "AllInOneIMEInputController.handle"])
    }

    @Test func anExceptionWithoutASignalIsNamedByItsTypeAlone() throws {
        let exception = #"{"codes":"0x0000000000000001, 0x0000000000000000","rawCodes":[1,0],"type":"EXC_GUARD"}"#
        let report = try #require(CrashReports.parse(Self.report(exception: exception)))
        #expect(report.name == "EXC_GUARD")
    }

    /// An uncaught Objective-C exception: the backtrace it was raised from, not the abort the faulting thread shows.
    @Test func theLastExceptionBacktraceIsTheStackWhenThereIsOne() throws {
        let backtrace = #"[{"imageOffset":45000,"symbol":"__exceptionPreprocess","symbolLocation":176,"imageIndex":5},{"imageOffset":102400,"symbol":"objc_exception_throw","symbolLocation":88,"imageIndex":6},{"imageOffset":65536,"symbol":"SettingsWindow.save()","symbolLocation":64,"imageIndex":0},{"imageOffset":4096,"imageIndex":0},{"imageOffset":61440,"symbol":"closure #2 in HangLog.start()","symbolLocation":12,"imageIndex":0}]"#
        let report = try #require(CrashReports.parse(Self.report(lastExceptionBacktrace: backtrace)))
        #expect(report.stack == ["CoreFoundation __exceptionPreprocess + 176", "libobjc.A.dylib objc_exception_throw + 88",
                                 "AllInOneIME SettingsWindow.save + 64", "AllInOneIME + 0x1000", "AllInOneIME HangLog.start + 12"],
                "\(report.stack)")
        #expect(RecentProblems.ownFrames(report.stack) == ["SettingsWindow.save", "HangLog.start"])
        #expect(report.name == "EXC_CRASH:SIGABRT")
    }

    @Test func whatIsNotACrashReportIsNothing() {
        #expect(CrashReports.parse(Self.report(bugType: "211")) == nil, "an analytics report")
        #expect(CrashReports.parse(Self.report(bugType: "288")) == nil, "a stackshot")
        #expect(CrashReports.parse("") == nil)
        #expect(CrashReports.parse("Process: AllInOneIME [4242]\nPath: /Library/Input Methods/AllInOneIME.app") == nil)
        #expect(CrashReports.parse(#"{"bug_type":"309","timestamp":"2026-12-13 10:12:13.00 +0800"}"# + "\nnot json") == nil)
    }

    /// The application-specific information (where an uncaught exception's reason is) is never read into it.
    @Test func theReportsFreeTextIsNeverInIt() throws {
        let plain = try #require(CrashReports.parse(Self.report()))
        let backtrace = #"[{"imageOffset":45000,"symbol":"__exceptionPreprocess","symbolLocation":176,"imageIndex":5}]"#
        let raised = try #require(CrashReports.parse(Self.report(lastExceptionBacktrace: backtrace)))
        for report in [plain, raised] {
            let read = String(describing: report)
            #expect(!read.contains(Self.secretReason) && !read.contains("4711"), "\(read)")
            #expect(!read.contains("Terminating app") && !read.contains("abort() called"), "\(read)")
            #expect(!read.contains("/Library/Input Methods") && !read.contains("\\/Library"), "a path is in it: \(read)")
        }
    }

    // MARK: - The newest of a folder

    @Test func theNewestIsTheInputMethodsReportModifiedLast() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AuditECrashReports-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let now = Date()
        func write(_ name: String, type: String, modified: Date) throws {
            let exception = #"{"type":"\#(type)","signal":"SIGABRT"}"#
            let file = folder.appendingPathComponent(name)
            try Self.report(exception: exception).write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
        }
        // The name sorts first, the modification is the latest of the input method's reports.
        try write("AllInOneIME-2026-12-01-080000.ips", type: "EXC_NEWEST", modified: now.addingTimeInterval(-3600))
        try write("AllInOneIME-2026-12-12-101010.ips", type: "EXC_OLDER", modified: now.addingTimeInterval(-2 * 86400))
        try write("AllInOneIME-2026-12-11-101010.ips", type: "EXC_OLDEST", modified: now.addingTimeInterval(-3 * 86400))
        // Later, but not the input method's .ips reports.
        try write("AllInOneIMESettings-2026-12-13-111111.ips", type: "EXC_SETTINGS", modified: now)
        try write("Safari-2026-12-13-111111.ips", type: "EXC_SAFARI", modified: now)
        try write("AllInOneIME-2026-12-13-120000.diag", type: "EXC_DIAG", modified: now)
        try write("AllInOneIME-2026-12-13-120000.ips.txt", type: "EXC_TXT", modified: now)

        #expect(CrashReports.newest(in: folder)?.name == "EXC_NEWEST:SIGABRT")
        #expect(CrashReports.newest(in: folder, process: "AllInOneIMESettings")?.name == "EXC_SETTINGS:SIGABRT")
        #expect(CrashReports.newest(in: folder, process: "Mail") == nil)
    }

    @Test func noReportIsNothing() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AuditECrashReports-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(CrashReports.newest(in: folder) == nil, "an empty folder")
        #expect(CrashReports.newest(in: folder.appendingPathComponent("missing")) == nil, "a folder that isn't there")
    }

    // MARK: - An exception AppKit catches crashes

    @Test func crashOnExceptionsIsRegisteredInTheDefaultsGiven() throws {
        let suite = "AuditECrashReportTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let key = "NSApplicationCrashOnExceptions"
        defer {
            defaults.removePersistentDomain(forName: suite)
            // The registration domain is the process's own, whichever defaults register in it: back to what it reads
            // as when nothing is registered, for the other tests of this process.
            defaults.register(defaults: [key: false])
        }
        ExceptionLog.crashOnExceptions(defaults)
        #expect(defaults.bool(forKey: key))
        #expect(defaults.volatileDomain(forName: UserDefaults.registrationDomain)[key] as? Bool == true, "not registered")
        #expect(defaults.persistentDomain(forName: suite)?[key] == nil, "written to the user's defaults, not registered")
    }

    // MARK: - The input method's sources

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The Swift source at `path` without comments.
    func code(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    /// Registered before the application is made, at the input method's start.
    @Test func theInputMethodCrashesOnExceptionsFromItsStart() throws {
        let main = try code("Sources/AllInOneIME/main.swift")
        let start = try #require(main.range(of: "func runServer("), "no runServer in main.swift")
        let end = main[start.upperBound...].range(of: "\n}\n")?.lowerBound ?? main.endIndex
        let runServer = main[start.lowerBound..<end]
        let crash = try #require(runServer.range(of: "ExceptionLog.crashOnExceptions()"), "runServer doesn't register it")
        let app = try #require(runServer.range(of: "NSApplication.shared"), "runServer makes no application")
        #expect(crash.lowerBound < app.lowerBound, "registered after the application is made")
    }

    @Test func theNewestCrashReportIsRecordedAtLaunch() throws {
        let hangLog = try code("Sources/AllInOneIME/HangLog.swift")
        #expect(hangLog.contains("CrashReports.newest("), "HangLog doesn't read the newest crash report")
        #expect(hangLog.contains("record(.crash"), "HangLog doesn't record a crash into RecentProblems")
    }
}
