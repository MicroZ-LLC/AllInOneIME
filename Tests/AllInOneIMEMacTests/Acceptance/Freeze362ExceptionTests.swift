import AllInOneIMETestSupport
import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct Freeze362ExceptionTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static let internalInconsistency = "NSInternalInconsistencyException"
    static let geometry = "NSWindow geometry should only be modified on the main thread!"

    @Test(arguments: [
        geometry,
        "NSWindow drag regions should only be invalidated on the main thread!",
        "NSView must be used from main thread only",
    ])
    func aMainThreadOnlyExceptionRaisedOffTheMainThreadAndSwallowedEndsTheProcessAfterItIsLogged(reason: String) throws {
        let run = try Self.run(place: "off", name: Self.internalInconsistency, reason: reason)
        #expect(run.lines.contains { $0.hasPrefix("LOG name=\(Self.internalInconsistency) onMain=false") },
                "the exception wasn't logged (as `ExceptionLog` reports it) before the process ended: \(run)")
        #expect(!run.lines.contains("SURVIVED"), "the process went on after the exception was swallowed (it would freeze): \(run)")
        #expect(run.signal == SIGABRT, "the child should end with SIGABRT (status 6, uncaught signal), not \(run.ended): \(run)")
    }

    @Test func anotherExceptionRaisedOffTheMainThreadIsLoggedAndTheProcessRunsOn() throws {
        let run = try Self.run(place: "off", name: "NSRangeException", reason: "index 3 beyond bounds for empty array")
        #expect(run.lines.contains { $0.hasPrefix("LOG name=NSRangeException onMain=false") }, "\(run)")
        #expect(run.lines.contains("SURVIVED"), "an exception of another kind ended the process: \(run)")
        #expect(run.signal == nil && run.status == 0, "\(run)")
    }

    @Test(arguments: [geometry, "NSView must be used from main thread only"])
    func theSameReasonRaisedOnTheMainThreadIsLoggedAndTheProcessRunsOn(reason: String) throws {
        let run = try Self.run(place: "main", name: Self.internalInconsistency, reason: reason)
        #expect(run.lines.contains { $0.hasPrefix("LOG name=\(Self.internalInconsistency) onMain=true") }, "\(run)")
        #expect(run.lines.contains("SURVIVED"), "an exception raised on the main thread ended the process: \(run)")
        #expect(run.signal == nil && run.status == 0, "\(run)")
    }

    @Test(arguments: ["the main thread is busy, retry later", "callback finished on the main thread queue after 3 tries"])
    func aReasonThatOnlyMentionsTheMainThreadRaisedOffItIsLoggedAndTheProcessRunsOn(reason: String) throws {
        let run = try Self.run(place: "off", name: Self.internalInconsistency, reason: reason)
        #expect(run.lines.contains { $0.hasPrefix("LOG name=\(Self.internalInconsistency) onMain=false") }, "\(run)")
        #expect(run.lines.contains("SURVIVED"), "a reason that merely mentions the main thread ended the process: \(run)")
        #expect(run.signal == nil && run.status == 0, "\(run)")
    }

    struct Run: CustomStringConvertible {
        var lines: [String]
        var signal: Int32?
        var status: Int32
        var ended: String { signal.map { "signal \($0)" } ?? "exit \(status)" }
        var description: String { "[\(ended)] " + lines.joined(separator: " | ") }
    }

    struct Failure: Error, CustomStringConvertible { let description: String }

    static let compiled: Result<URL, Error> = Result { try compile() }

    static func run(place: String, name: String, reason: String) throws -> Run {
        let executable = try compiled.get()
        let home = TestScratch.temporary("freeze362-exception-home-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let log = home.appendingPathComponent("output.log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = executable
        process.arguments = [place, name, reason]
        process.currentDirectoryURL = repository
        process.environment = ProcessInfo.processInfo.environment.merging(["CFFIXED_USER_HOME": home.path, "HOME": home.path]) { $1 }
        process.standardOutput = handle
        process.standardError = FileHandle.nullDevice
        try process.run()
        let deadline = Date().addingTimeInterval(60)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
            throw Failure(description: "the child timed out (a hang?)")
        }
        try handle.synchronize()
        let said = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        return Run(lines: said.split(separator: "\n").map(String.init),
                   signal: process.terminationReason == .uncaughtSignal ? process.terminationStatus : nil,
                   status: process.terminationStatus)
    }

    private static func compile() throws -> URL {
        let scratch = TestScratch.temporary("freeze362-exception-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("main.swift"), header = scratch.appendingPathComponent("Raise.h")
        let objc = scratch.appendingPathComponent("Raise.m"), object = scratch.appendingPathComponent("Raise.o")
        try childSource.write(to: main, atomically: true, encoding: .utf8)
        try raiseHeader.write(to: header, atomically: true, encoding: .utf8)
        try raiseSource.write(to: objc, atomically: true, encoding: .utf8)
        let clang = Process()
        clang.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        clang.arguments = ["clang", "-fobjc-arc", "-c", objc.path, "-o", object.path]
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else { throw Failure(description: "clang failed on Raise.m") }
        let executable = scratch.appendingPathComponent("freeze362-exception")
        let swift = try SourceCompiler.compile(repository: repository, sources: ["-import-objc-header", header.path, main.path],
                                               extraObjects: [object.path], executable: executable, timeout: 600)
        guard swift.status == 0 else { throw Failure(description: swift.output) }
        return executable
    }

    static let raiseHeader = """
        #import <Foundation/Foundation.h>
        void RaiseAndSwallow(NSString * _Nonnull name, NSString * _Nonnull reason);
        """

    static let raiseSource = """
        #import "Raise.h"
        void RaiseAndSwallow(NSString *name, NSString *reason) {
            @try { [NSException raise:name format:@"%@", reason]; }
            @catch (NSException *exception) { (void)exception; }
        }
        """

    static let childSource = """
        import AllInOneIMEMac
        import Foundation

        func say(_ line: String) { print(line); fflush(stdout) }
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments.count == 3 else { say("FAIL arguments"); exit(2) }
        let (place, name, reason) = (arguments[0], arguments[1], arguments[2])

        ExceptionLog.install { raised in say("LOG name=\\(raised.name) onMain=\\(raised.onMain) thread=\\(raised.thread)") }
        if place == "main" {
            RaiseAndSwallow(name, reason)
        } else {
            let done = DispatchSemaphore(value: 0)
            let thread = Thread {
                RaiseAndSwallow(name, reason)
                done.signal()
            }
            thread.name = "freeze362-raiser"
            thread.start()
            _ = done.wait(timeout: .now() + 30)
        }
        say("SURVIVED")
        exit(0)
        """
}
