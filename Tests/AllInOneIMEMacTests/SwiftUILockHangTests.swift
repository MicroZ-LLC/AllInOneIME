import AllInOneIMETestSupport
import Foundation
import Testing

/// The 0.7.8 hang's mechanism, run in a child process (it hangs for good): a thread other than the main one updates a
/// SwiftUI view and an Objective-C exception is raised inside the update; a frame above catches it and hands it to
/// HIServices' `_HIE_WillSwallowException`, as AppKit, HIToolbox and InputMethodKit do when they swallow one (the
/// spindump's "HIE: __ …" thread is the telltale that leaves: "__", it was swallowed off the main thread). SwiftUI's
/// lock stays taken by that thread, and the main thread's next SwiftUI update waits for it forever
/// (`_MovableLockLock`), as the input method's did. The child runs the input method's own logging (`ExceptionLog`,
/// `MainThreadWatchdog`): these tests check that it names the raising thread and the update the exception came out
/// of, and the stalled main thread's wait. Raised outside any SwiftUI update, the same exception hangs nothing.
/// Which code of the input method's process raised it was not found: this is the mechanism and its logging only.
@Suite(.serialized)
struct SwiftUILockHangTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test(.enabled(if: swallowFound,
                   "HIServices' private _HIE_WillSwallowException isn't on this macOS: its swallowing can't be made"))
    func anExceptionSwallowedInsideASwiftUIUpdateOffTheMainThreadHangsTheMainThreadAndIsLogged() throws {
        let output = try Self.run("inside-update")
        let lines = output.split(separator: "\n").map(String.init)
        let exception = lines.first { $0.hasPrefix("EXCEPTION name=NSRangeException") } ?? ""
        #expect(exception.contains("thread=view-updater")
                && exception.contains("onMain=false"), "the exception wasn't logged with its thread: \(output)")
        #expect(exception.contains("swiftUIFrames=true"), "the raising stack doesn't show the SwiftUI update: \(output)")
        // The telltale's name is HIServices' own, and may change with macOS: then a known issue, not a failure.
        withKnownIssue("no \"HIE: __ …\" thread: HIServices may name its telltale otherwise on this macOS",
                       isIntermittent: true) {
            #expect(lines.contains { $0.hasPrefix("TELLTALE HIE: __ ") }, "no off-main telltale thread: \(output)")
        }
        #expect(lines.contains { $0.hasPrefix("WATCHDOG main thread stalled: no answer for ") }, "no stall told: \(output)")
        let stack = lines.filter { $0.hasPrefix("WATCHDOG ") }.joined(separator: "\n")
        #expect(stack.contains("_MovableLockLock"), "the main thread isn't waiting for SwiftUI's lock: \(output)")
        #expect(lines.last == "HUNG", "\(output)")
    }

    @Test func theSameExceptionOutsideAnyUpdateHangsNothing() throws {
        let output = try Self.run("outside-update")
        #expect(output.contains("EXCEPTION name=NSRangeException"), "\(output)")
        #expect(!output.contains("WATCHDOG main thread stalled"), "\(output)")
        #expect(output.split(separator: "\n").last == "ANSWERS", "\(output)")
    }

    static let compiled: Result<URL, Error> = Result { try compile() }

    /// Whether HIServices has the function the system's frameworks hand an exception they swallow to (private).
    static let swallowFound: Bool = {
        let services = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_NOW)
        return services.flatMap { dlsym($0, "_HIE_WillSwallowException") } != nil
    }()

    /// The child's output, run with `mode` (compiled once).
    static func run(_ mode: String) throws -> String {
        let executable = try compiled.get()
        let process = Process()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = [mode]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let deadline = Date().addingTimeInterval(60)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func compile() throws -> URL {
        let scratch = TestScratch.temporary("swiftui-lock-hang-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("main.swift"), header = scratch.appendingPathComponent("Swallow.h")
        let objc = scratch.appendingPathComponent("Swallow.m"), object = scratch.appendingPathComponent("Swallow.o")
        try childSource.write(to: main, atomically: true, encoding: .utf8)
        try swallowHeader.write(to: header, atomically: true, encoding: .utf8)
        try swallowSource.write(to: objc, atomically: true, encoding: .utf8)
        let clang = Process()
        clang.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        clang.arguments = ["clang", "-fobjc-arc", "-c", objc.path, "-o", object.path]
        try clang.run()
        clang.waitUntilExit()
        guard clang.terminationStatus == 0 else { throw CompileFailure(description: "clang failed on Swallow.m") }
        let executable = scratch.appendingPathComponent("swiftui-lock-hang")
        let swift = try SourceCompiler.compile(repository: repository, sources: ["-import-objc-header", header.path, main.path],
                                               extraObjects: [object.path], executable: executable, timeout: 600)
        guard swift.status == 0 else { throw CompileFailure(description: swift.output) }
        return executable
    }

    struct CompileFailure: Error, CustomStringConvertible { let description: String }

    static let swallowHeader = """
        #import <Foundation/Foundation.h>
        NSString * _Nullable RunSwallowing(void (^ _Nonnull block)(void));
        void RaiseRange(void);
        NSArray<NSString *> * _Nonnull ThreadNames(void);
        """

    /// The catching frame (as the system's frameworks catch and swallow), an exception raised from Objective-C, and the
    /// process's thread names (for the telltale).
    static let swallowSource = """
        #import "Swallow.h"
        #import <dlfcn.h>
        #import <mach/mach.h>
        #import <pthread.h>
        NSString *RunSwallowing(void (^block)(void)) {
            @try { block(); return nil; }
            @catch (NSException *exception) {
                void *services = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_NOW);
                void (*swallow)(NSException *) = (void (*)(NSException *))dlsym(services, "_HIE_WillSwallowException");
                if (swallow) swallow(exception);
                return exception.name;
            }
        }
        void RaiseRange(void) { NSArray *none = @[]; (void)[none objectAtIndex:3]; }
        NSArray<NSString *> *ThreadNames(void) {
            NSMutableArray *names = [NSMutableArray array];
            thread_act_array_t threads; mach_msg_type_number_t count = 0;
            if (task_threads(mach_task_self(), &threads, &count) != KERN_SUCCESS) return names;
            for (mach_msg_type_number_t i = 0; i < count; i++) {
                pthread_t thread = pthread_from_mach_thread_np(threads[i]);
                char name[256] = {0};
                if (thread) pthread_getname_np(thread, name, sizeof name);
                if (name[0]) [names addObject:@(name)];
            }
            return names;
        }
        """

    /// A window with a SwiftUI view; a thread of its own (as the spindump's) updates another SwiftUI view whose body
    /// raises (`inside-update`), or raises outside any update (`outside-update`); then the main thread updates the
    /// window's view. Prints what `ExceptionLog` and `MainThreadWatchdog` told, and HUNG or ANSWERS.
    static let childSource = """
        import AllInOneIMEMac
        import AppKit
        import SwiftUI

        final class Flag: @unchecked Sendable { var raise = false }
        let flag = Flag()
        func say(_ line: String) { print(line); fflush(stdout) }

        struct Shown: View { var body: some View { Text("shown").frame(width: 200, height: 40) } }
        struct Raising: View {
            var body: some View {
                if flag.raise { RaiseRange() }
                return Text("raising")
            }
        }

        let mode = CommandLine.arguments.dropFirst().first ?? "inside-update"
        ExceptionLog.install { raised in
            let swiftUI = raised.stack.contains { $0.contains("SwiftUI") }
            say("EXCEPTION name=\\(raised.name) thread=\\(raised.thread) onMain=\\(raised.onMain) swiftUIFrames=\\(swiftUI)")
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 240, height: 80), styleMask: [.titled], backing: .buffered,
                              defer: false)
        let shown = NSHostingView(rootView: Shown())
        window.contentView = shown
        window.orderFrontRegardless()

        final class Kept: @unchecked Sendable { var watchdog: MainThreadWatchdog? }
        let kept = Kept()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            // Started once the window, its view and the run loop are up: a start slowed by a loaded Mac isn't a stall.
            kept.watchdog = MainActor.assumeIsolated { MainThreadWatchdog(limit: 2, every: 0.25) { line in
                say("WATCHDOG " + line.replacingOccurrences(of: "\\n", with: "\\nWATCHDOG "))
                guard line.hasPrefix("main thread stack while stalled") else { return }
                for name in ThreadNames() where name.hasPrefix("HIE: ") { say("TELLTALE " + name) }
                say("HUNG")
                _exit(0)
            } }
            let updater = Thread {
                flag.raise = true
                _ = RunSwallowing {
                    if mode == "inside-update" {
                        let view = NSHostingView(rootView: Raising())
                        view.frame = NSRect(x: 0, y: 0, width: 200, height: 40)
                        view.layout()
                    } else {
                        RaiseRange()
                    }
                }
                Thread.sleep(forTimeInterval: 30)  // alive, as the spindump's threads were: the lock's owner still exists
            }
            updater.name = "view-updater"
            updater.start()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                window.setContentSize(NSSize(width: 260, height: 90))
                shown.layoutSubtreeIfNeeded()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    say("ANSWERS")
                    _exit(0)
                }
            }
        }
        app.run()
        """
}
