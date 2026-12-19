import Foundation
import ObjectiveC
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

/// The Objective-C exceptions the input method's process raises, logged with the thread and the stack each was raised
/// on (0.7.8, after a hang: one raised on a thread other than the main one while SwiftUI's lock was held was caught
/// and swallowed by the system's frameworks, which left the lock taken and the main thread waiting for it for good).
/// Such an exception never reaches an uncaught exception handler, so it is taken as it is raised, from the runtime's
/// exception preprocessor (objc/objc-exception.h), before anything catches it and while its stack is still there;
/// the preprocessor before it (CoreFoundation's) still runs first. An uncaught one is logged by the uncaught exception
/// handler too, before the one there before. How many are logged a run is `ExceptionBudget`'s: a framework that raises
/// one over and over doesn't flood the log, and the kind looked for (raised off the main thread about the main thread)
/// isn't crowded out by it.
public enum ExceptionLog {
    /// The runtime's `objc_exception_preprocessor` with the exception as a plain pointer: Swift adds no retain or
    /// release to the call, which the runtime makes from C.
    public typealias Preprocessor = @convention(c) (UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?
    public static let reasonLimit = 200

    private struct State: @unchecked Sendable {  // the C function pointers it holds are plain addresses
        var report: (@Sendable (RaisedException) -> Void)?
        var previous: Preprocessor?
        var previousUncaught: (@convention(c) (NSException) -> Void)?
        var budget = ExceptionBudget()
    }
    private static let state = OSAllocatedUnfairLock(initialState: State())

    /// Starts logging to `report` (called on the raising thread); once per process, a later call only changes `report`.
    /// The preprocessor is set and the one before it kept in one hold of the lock: one raised meanwhile on another
    /// thread waits in `preprocess` for it, so CoreFoundation's always runs first.
    public static func install(report: @escaping @Sendable (RaisedException) -> Void) {
        state.withLock { state in
            let first = state.report == nil
            state.report = report
            guard first else { return }
            let previous = objc_setExceptionPreprocessor(unsafeBitCast(preprocess, to: objc_exception_preprocessor.self))
            state.previous = unsafeBitCast(previous, to: Preprocessor?.self)
            state.previousUncaught = NSGetUncaughtExceptionHandler()
            NSSetUncaughtExceptionHandler(uncaught)
        }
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
        let name = exception.name.rawValue, reason = exception.reason ?? "", onMain = Thread.isMainThread
        // One raised off the main thread that says a window operation must be done on it ends the process (a crash report;
        // macOS starts the input method again): a framework that swallows it leaves SwiftUI's lock taken and the main
        // thread waits for it for good, which froze typing in every app (#362, the owner's decision). Logged first, then abort.
        let fatal = !onMain && ExceptionBudget.isMainThreadOnly(reason: reason)
        let report = state.withLock { state -> (@Sendable (RaisedException) -> Void)? in
            uncaught || fatal || state.budget.allows(name: name, reason: reason, onMain: onMain) ? state.report : nil
        }
        report?(RaisedException(name: name, reason: String(reason.prefix(reasonLimit)), thread: threadName(),
                                onMain: onMain, stack: stack(), uncaught: uncaught))
        if fatal { abort() }
    }

    /// An Objective-C exception AppKit catches (raised in an event, a timer, a run loop's source) crashes the process,
    /// with a crash report, instead of being logged and run on from (0.7.8's audit, the owner's decision): what raised it
    /// may have left a lock taken, and an input method run on with a lock taken freezes typing in every app. Registered
    /// (never written to the user's defaults), before the application is made, which reads it.
    public static func crashOnExceptions(_ defaults: UserDefaults = .standard) {
        defaults.register(defaults: ["NSApplicationCrashOnExceptions": true])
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

/// Which of the exceptions raised `ExceptionLog` logs in a run. Of one kind (its name and its reason's first 80
/// characters), 5; of at most 200 kinds; past that, only those raised off the main thread, 50 more. An exception raised
/// off the main thread whose reason is about the main thread ("… only be modified on the main thread!", as the one
/// that left SwiftUI's lock taken may be) is logged past those limits too, 50 more a run.
public struct ExceptionBudget: Sendable {
    public static let perKind = 5, kinds = 200, pastKinds = 50, aboutMain = 50
    static let kindReason = 80

    private var logged: [String: Int] = [:]
    private var pastKindsLogged = 0, aboutMainLogged = 0

    public init() {}

    /// Whether to log the exception `name` with `reason`, raised on the main thread or not; counted if so.
    public mutating func allows(name: String, reason: String, onMain: Bool) -> Bool {
        if withinLimits(kind: name + "\n" + reason.prefix(Self.kindReason), onMain: onMain) { return true }
        guard !onMain, aboutMainLogged < Self.aboutMain, reason.range(of: "main thread", options: .caseInsensitive) != nil
        else { return false }
        aboutMainLogged += 1
        return true
    }

    /// Whether `reason` says something must be done only on the main thread ("NSWindow geometry should only be modified on
    /// the main thread!", "NSView must be used from main thread only"), not merely that it is mentioned ("the main thread
    /// is busy"). Raised off the main thread, such an exception ends the process (`ExceptionLog`, the owner's decision on
    /// #362's freeze), so the rule is narrow: "main thread" with "should only be", "must be", or "only" before "on"/"from".
    public static func isMainThreadOnly(reason: String) -> Bool {
        let reason = reason.lowercased()
        guard reason.contains("main thread") else { return false }
        return reason.contains("should only be") || reason.contains("must be")
            || reason.range(of: #"\bonly\b.*\b(on|from)\b"#, options: .regularExpression) != nil
    }

    private mutating func withinLimits(kind: String, onMain: Bool) -> Bool {
        if let count = logged[kind] {
            guard count < Self.perKind else { return false }
            logged[kind] = count + 1
            return true
        }
        if logged.count < Self.kinds {
            logged[kind] = 1
            return true
        }
        guard !onMain, pastKindsLogged < Self.pastKinds else { return false }
        pastKindsLogged += 1
        return true
    }
}
