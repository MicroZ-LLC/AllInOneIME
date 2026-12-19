import AllInOneIMETestSupport
import Foundation
import Testing

// Issue #362 (0.7.7), decision (d): a cheap self-test guard, in the test target only. `NSWindow`'s geometry setters called
// off the main thread are what the freeze's exception came from (HANG-REPRO.md section A: setContentMinSize: raises
// "NSWindow geometry should only be modified on the main thread!", the others trap inside AppKit with no name). The guard
// is a dylib built at test time from `Freeze362GeometryGuard.source` (an Objective-C constructor that swizzles
// setFrame:display:, setFrame:display:animate:, setContentSize:, setFrameOrigin:, setFrameTopLeftPoint:, setContentMinSize:,
// setContentMaxSize:, setMinSize:, setMaxSize:): called off the main thread it prints `GEOMETRY-GUARD off-main <selector>`
// and a stack to stderr (and to the file in FREEZE362_GUARD_LOG), then traps (`__builtin_trap`), unless
// FREEZE362_GUARD_MODE=log (only reports and calls the original). It is loaded with DYLD_INSERT_LIBRARIES into a process
// that inherits the variable: the children of the existing panel/window tests inherit the test process's environment.
// The tests here prove it on a tiny child: an off-main setFrame and setContentMinSize trap and are named, on main nothing
// happens, and without the guard the off-main minimum-size set raises (caught) instead of trapping.
//
// Run the existing tests under it (needs `DYLD_INSERT_LIBRARIES` to reach the test children): see Freeze362's report.
enum Freeze362GeometryGuard {
    struct Failure: Error, CustomStringConvertible { let description: String }

    static let compiled: Result<(guardLibrary: URL, child: URL), Error> = Result { try build() }

    struct Run: CustomStringConvertible {
        var output: String
        var signal: Int32?
        var status: Int32
        var description: String { "[\(signal.map { "signal \($0)" } ?? "exit \(status)")] \(output)" }
    }

    /// The proof child run with `mode` ("main", "off-frame", "off-min"), the guard in or not.
    static func run(_ mode: String, guarded: Bool) throws -> Run {
        let built = try compiled.get()
        let log = TestScratch.temporary("freeze362-guard-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: log) }
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        let process = Process()
        process.executableURL = built.child
        process.arguments = [mode]
        var environment = ProcessInfo.processInfo.environment
        environment["DYLD_INSERT_LIBRARIES"] = guarded ? built.guardLibrary.path : nil
        environment["FREEZE362_GUARD_MODE"] = nil
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        try process.run()
        let deadline = Date().addingTimeInterval(60)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
            throw Failure(description: "the child timed out")
        }
        try handle.synchronize()
        return Run(output: (try? String(contentsOf: log, encoding: .utf8)) ?? "",
                   signal: process.terminationReason == .uncaughtSignal ? process.terminationStatus : nil,
                   status: process.terminationStatus)
    }

    private static func build() throws -> (guardLibrary: URL, child: URL) {
        let scratch = TestScratch.temporary("freeze362-geometry-guard-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let guardSource = scratch.appendingPathComponent("Guard.m"), childSource = scratch.appendingPathComponent("Child.m")
        try source.write(to: guardSource, atomically: true, encoding: .utf8)
        try proofChild.write(to: childSource, atomically: true, encoding: .utf8)
        let library = scratch.appendingPathComponent("libfreeze362guard.dylib"), child = scratch.appendingPathComponent("proof-child")
        try clang(["-dynamiclib", "-fobjc-arc", "-framework", "AppKit", guardSource.path, "-o", library.path])
        try clang(["-fobjc-arc", "-framework", "AppKit", childSource.path, "-o", child.path])
        return (library, child)
    }

    private static func clang(_ arguments: [String]) throws {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = ["clang"] + arguments
        process.standardError = pipe
        try process.run()
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure(description: "clang \(arguments): \(text)") }
    }

    // GUARD-SOURCE-BEGIN
    static let source = #"""
        #import <AppKit/AppKit.h>
        #import <execinfo.h>
        #import <objc/runtime.h>
        #import <pthread.h>

        static void guard(const char *selector) {
            if (pthread_main_np()) return;
            char name[128] = {0};
            pthread_getname_np(pthread_self(), name, sizeof name);
            fprintf(stderr, "GEOMETRY-GUARD off-main %s process=%s thread=%s\n", selector, getprogname(), name);
            void *frames[40];
            int count = backtrace(frames, 40);
            backtrace_symbols_fd(frames, count, STDERR_FILENO);
            const char *path = getenv("FREEZE362_GUARD_LOG");
            if (path) {
                FILE *file = fopen(path, "a");
                if (file) {
                    fprintf(file, "GEOMETRY-GUARD off-main %s process=%s thread=%s\n", selector, getprogname(), name);
                    fflush(file);
                    backtrace_symbols_fd(frames, count, fileno(file));
                    fclose(file);
                }
            }
            const char *mode = getenv("FREEZE362_GUARD_MODE");
            if (!mode || strcmp(mode, "log") != 0) __builtin_trap();
        }

        static IMP original(SEL selector) { return method_getImplementation(class_getInstanceMethod([NSWindow class], selector)); }
        static void replace(SEL selector, id block) {
            method_setImplementation(class_getInstanceMethod([NSWindow class], selector), imp_implementationWithBlock(block));
        }
        static void replaceSize(SEL selector) {
            IMP imp = original(selector);
            replace(selector, ^(NSWindow *window, NSSize size) {
                guard(sel_getName(selector));
                ((void (*)(id, SEL, NSSize))imp)(window, selector, size);
            });
        }
        static void replacePoint(SEL selector) {
            IMP imp = original(selector);
            replace(selector, ^(NSWindow *window, NSPoint point) {
                guard(sel_getName(selector));
                ((void (*)(id, SEL, NSPoint))imp)(window, selector, point);
            });
        }

        __attribute__((constructor)) static void install(void) {
            SEL display = @selector(setFrame:display:), animate = @selector(setFrame:display:animate:);
            IMP displayImp = original(display), animateImp = original(animate);
            replace(display, ^(NSWindow *window, NSRect frame, BOOL flag) {
                guard("setFrame:display:");
                ((void (*)(id, SEL, NSRect, BOOL))displayImp)(window, display, frame, flag);
            });
            replace(animate, ^(NSWindow *window, NSRect frame, BOOL flag, BOOL animated) {
                guard("setFrame:display:animate:");
                ((void (*)(id, SEL, NSRect, BOOL, BOOL))animateImp)(window, animate, frame, flag, animated);
            });
            replaceSize(@selector(setContentSize:));
            replaceSize(@selector(setContentMinSize:));
            replaceSize(@selector(setContentMaxSize:));
            replaceSize(@selector(setMinSize:));
            replaceSize(@selector(setMaxSize:));
            replacePoint(@selector(setFrameOrigin:));
            replacePoint(@selector(setFrameTopLeftPoint:));
            fprintf(stderr, "GEOMETRY-GUARD loaded in %s\n", getprogname());
            const char *path = getenv("FREEZE362_GUARD_LOG");
            FILE *file = path ? fopen(path, "a") : NULL;
            if (file) { fprintf(file, "GEOMETRY-GUARD loaded in %s\n", getprogname()); fclose(file); }
        }
        """#
    // GUARD-SOURCE-END

    /// A window, its geometry set on the main thread ("main") or on a thread of its own ("off-frame": setFrame:display:,
    /// "off-min": setContentMinSize: inside @try, as a framework that swallows what it raises).
    static let proofChild = #"""
        #import <AppKit/AppKit.h>
        int main(int argc, const char **argv) {
            @autoreleasepool {
                NSString *mode = argc > 1 ? @(argv[1]) : @"main";
                [NSApplication sharedApplication];
                NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100) styleMask:NSWindowStyleMaskTitled
                                                                 backing:NSBackingStoreBuffered defer:YES];
                if ([mode isEqualToString:@"main"]) {
                    [window setFrame:NSMakeRect(0, 0, 300, 120) display:NO];
                    window.contentMinSize = NSMakeSize(100, 50);
                    puts("MAIN-OK");
                    return 0;
                }
                NSThread *thread = [[NSThread alloc] initWithBlock:^{
                    @try {
                        if ([mode isEqualToString:@"off-frame"]) [window setFrame:NSMakeRect(0, 0, 300, 120) display:NO];
                        else window.contentMinSize = NSMakeSize(100, 50);
                        puts("OFF-RETURNED");
                    } @catch (NSException *exception) {
                        printf("RAISED %s\n", exception.name.UTF8String);
                    }
                    fflush(stdout);
                    exit(0);
                }];
                thread.name = @"freeze362-geometry";
                [thread start];
                sleep(20);
            }
            return 1;
        }
        """#
}

@Suite(.serialized)
struct Freeze362GeometryGuardTests {
    typealias Guard = Freeze362GeometryGuard

    @Test(arguments: [("off-frame", "setFrame:display:"), ("off-min", "setContentMinSize:")])
    func theGuardTrapsAndNamesAWindowGeometrySetOffTheMainThread(mode: String, selector: String) throws {
        let run = try Guard.run(mode, guarded: true)
        #expect(run.output.contains("GEOMETRY-GUARD off-main \(selector) "), "the selector isn't named: \(run)")
        #expect(run.signal != nil, "the guarded child wasn't stopped: \(run)")
        #expect(!run.output.contains("OFF-RETURNED") && !run.output.contains("RAISED"), "\(run)")
    }

    @Test func theGuardLetsAGeometrySetOnTheMainThreadThrough() throws {
        let run = try Guard.run("main", guarded: true)
        #expect(run.output.contains("GEOMETRY-GUARD loaded"), "the guard wasn't loaded (DYLD_INSERT_LIBRARIES): \(run)")
        #expect(run.output.contains("MAIN-OK") && run.signal == nil && run.status == 0, "\(run)")
        #expect(!run.output.contains("off-main"), "\(run)")
    }

    /// Without the guard the off-main minimum size raises a catchable exception: the guard is what makes it a trap.
    @Test func withoutTheGuardAnOffMainMinimumSizeIsRaisedAndCaught() throws {
        let run = try Guard.run("off-min", guarded: false)
        #expect(!run.output.contains("GEOMETRY-GUARD"), "\(run)")
        #expect(run.signal == nil && run.status == 0, "\(run)")
    }
}
