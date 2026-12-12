import Foundation
import os

/// An Objective-C exception as `ExceptionLog` tells it: what it is, where it was raised, never what was typed (the
/// reason, which may quote a string or an object, goes to the log as private, and only its start).
public struct RaisedException: Sendable, Equatable {
    public var name: String
    /// The reason's first 200 characters.
    public var reason: String
    /// The raising thread: its name, else its dispatch queue's label; "main" for the main thread.
    public var thread: String
    public var onMain: Bool
    /// The raising thread's stack as it was raised (`Thread.callStackSymbols`), or as the exception tells it (uncaught).
    public var stack: [String]
    public var uncaught: Bool
}

/// Every Objective-C exception the input method's process raises, logged with the thread and the stack it was raised
/// on (0.7.8, after a hang: one raised on a thread other than the main one while SwiftUI's lock was held was caught
/// and swallowed by the system's frameworks, which left the lock taken and the main thread waiting for it for good).
/// Such an exception never reaches an uncaught exception handler, so it is taken as it is raised, from the runtime's
/// exception preprocessor (objc/objc-exception.h), before anything catches it and while its stack is still there;
/// the preprocessor before it (CoreFoundation's) still runs first. An uncaught one is logged by the uncaught exception
/// handler too, before the one there before. Logs at most `perName` of each name per run: a framework that raises one
/// over and over doesn't flood the log.
public enum ExceptionLog {
    public typealias Preprocessor = @convention(c) (UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?
    public static let perName = 5
    public static let reasonLimit = 200

    private struct State: @unchecked Sendable {  // the C function pointers it holds are plain addresses
        var report: (@Sendable (RaisedException) -> Void)?
        var previous: Preprocessor?
        var previousUncaught: (@convention(c) (NSException) -> Void)?
        var logged: [String: Int] = [:]
    }
    private static let state = OSAllocatedUnfairLock(initialState: State())

    /// Starts logging to `report` (called on the raising thread); once per process, a later call only changes `report`.
    public static func install(report: @escaping @Sendable (RaisedException) -> Void) {
        let first = state.withLock { state -> Bool in
            defer { state.report = report }
            return state.report == nil
        }
        guard first else { return }
        let previous = objc_setExceptionPreprocessor(preprocess)
        let previousUncaught = NSGetUncaughtExceptionHandler()
        state.withLock { ($0.previous, $0.previousUncaught) = (previous, previousUncaught) }
        NSSetUncaughtExceptionHandler(uncaught)
    }

    /// The runtime's preprocessor: the one before (which records the exception's call stack), then the report.
    private static let preprocess: Preprocessor = { raised in
        let previous = state.withLock(\.previous)
        let thrown = previous.map { $0(raised) } ?? raised
        if let thrown, let exception = Unmanaged<AnyObject>.fromOpaque(thrown).takeUnretainedValue() as? NSException {
            tell(exception, stack: Thread.callStackSymbols, uncaught: false)
        }
        return thrown
    }

    private static let uncaught: @convention(c) (NSException) -> Void = { exception in
        tell(exception, stack: exception.callStackSymbols, uncaught: true)
        state.withLock(\.previousUncaught)?(exception)
    }

    /// `stack` read only for an exception logged (symbolizing it takes a moment).
    private static func tell(_ exception: NSException, stack: @autoclosure () -> [String], uncaught: Bool) {
        let name = exception.name.rawValue
        let report = state.withLock { state -> (@Sendable (RaisedException) -> Void)? in
            let count = state.logged[name, default: 0]
            guard uncaught || count < perName else { return nil }
            state.logged[name] = count + 1
            return state.report
        }
        report?(RaisedException(name: name, reason: String((exception.reason ?? "").prefix(reasonLimit)),
                                thread: threadName(), onMain: Thread.isMainThread, stack: stack(), uncaught: uncaught))
    }

    /// `lines` joined into messages of at most `limit` UTF-8 bytes each (the unified log cuts one at about 1 KB), a line
    /// longer than that cut to it.
    public static func chunked(_ lines: [String], limit: Int = 900) -> [String] {
        var chunks: [String] = [], current = ""
        for line in lines {
            var line = line
            while line.utf8.count > limit { line.removeLast() }
            if !current.isEmpty, current.utf8.count + 1 + line.utf8.count > limit {
                chunks.append(current)
                current = ""
            }
            current += current.isEmpty ? line : "\n" + line
        }
        return current.isEmpty ? chunks : chunks + [current]
    }

    /// The calling thread's name, else its queue's label ("main" on the main thread).
    static func threadName() -> String {
        if Thread.isMainThread { return "main" }
        if let name = Thread.current.name, !name.isEmpty { return name }
        return String(cString: __dispatch_queue_get_label(nil))
    }
}

@_silgen_name("objc_setExceptionPreprocessor")
private func objc_setExceptionPreprocessor(_ preprocessor: ExceptionLog.Preprocessor) -> ExceptionLog.Preprocessor?
