import Foundation
import ObjectiveC
import os

public struct RaisedException: Sendable, Equatable {
    public var name: String
    public var reason: String
    public var thread: String
    public var onMain: Bool
    public var stack: [String]
    public var uncaught: Bool
}

public enum ExceptionLog {
    public typealias Preprocessor = @convention(c) (UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?
    public static let reasonLimit = 200

    private struct State: @unchecked Sendable {
        var report: (@Sendable (RaisedException) -> Void)?
        var previous: Preprocessor?
        var previousUncaught: (@convention(c) (NSException) -> Void)?
        var budget = ExceptionBudget()
    }
    private static let state = OSAllocatedUnfairLock(initialState: State())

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

    private static let preprocess: Preprocessor = { raised in
        let previous = state.withLock(\.previous)
        let thrown = previous.map { $0(raised) } ?? raised
        if let thrown, let exception = Unmanaged<AnyObject>.fromOpaque(thrown).takeUnretainedValue() as? NSException {
            tell(exception, stack: returns(Thread.callStackReturnAddresses), uncaught: false)
        }
        return thrown
    }

    private static let uncaught: @convention(c) (NSException) -> Void = { exception in
        tell(exception, stack: returns(exception.callStackReturnAddresses), uncaught: true)
        state.withLock(\.previousUncaught)?(exception)
    }

    static func returns(_ addresses: [NSNumber]) -> [String] {
        MainThreadStack.symbols(addresses.map(\.uintValue), areAllReturns: true)
    }

    private static func tell(_ exception: NSException, stack: @autoclosure () -> [String], uncaught: Bool) {
        let name = exception.name.rawValue, reason = exception.reason ?? "", onMain = Thread.isMainThread
        let fatal = !onMain && ExceptionBudget.isMainThreadOnly(reason: reason)
        let report = state.withLock { state -> (@Sendable (RaisedException) -> Void)? in
            uncaught || fatal || state.budget.allows(name: name, reason: reason, onMain: onMain) ? state.report : nil
        }
        report?(RaisedException(name: name, reason: String(reason.prefix(reasonLimit)), thread: threadName(),
                                onMain: onMain, stack: stack(), uncaught: uncaught))
        if fatal { abort() }
    }

    public static func crashOnExceptions(_ defaults: UserDefaults = .standard) {
        defaults.register(defaults: ["NSApplicationCrashOnExceptions": true])
    }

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

    static func threadName() -> String {
        if Thread.isMainThread { return "main" }
        if let name = Thread.current.name, !name.isEmpty { return name }
        return String(cString: __dispatch_queue_get_label(nil))
    }
}

public struct ExceptionBudget: Sendable {
    public static let perKind = 5, kinds = 200, pastKinds = 50, aboutMain = 50
    static let kindReason = 80

    private var logged: [String: Int] = [:]
    private var pastKindsLogged = 0, aboutMainLogged = 0

    public init() {}

    public mutating func allows(name: String, reason: String, onMain: Bool) -> Bool {
        if withinLimits(kind: name + "\n" + reason.prefix(Self.kindReason), onMain: onMain) { return true }
        guard !onMain, aboutMainLogged < Self.aboutMain, reason.range(of: "main thread", options: .caseInsensitive) != nil
        else { return false }
        aboutMainLogged += 1
        return true
    }

    public static func isMainThreadOnly(reason: String) -> Bool {
        let reason = reason.lowercased()
        if reason.range(of: #"\bmust not be\b.*\bfrom a background thread\b"#, options: .regularExpression) != nil { return true }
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
