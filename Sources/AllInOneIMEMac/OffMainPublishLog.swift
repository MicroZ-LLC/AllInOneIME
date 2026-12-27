import Combine
import Foundation
import os

public enum OffMainPublishLog {
    public static func watch<O: ObservableObject>(_ object: O, report: @escaping @Sendable (String) -> Void = unifiedLog)
        -> AnyCancellable where O.ObjectWillChangePublisher == ObservableObjectPublisher
    {
        let name = String(describing: type(of: object))
        let told = OSAllocatedUnfairLock(initialState: false)
        return object.objectWillChange.sink { _ in
            guard !Thread.isMainThread,
                told.withLock({ told in
                    defer { told = true }; return !told
                })
            else { return }
            report(
                "objectWillChange of \(name) sent off the main thread, on \(ExceptionLog.threadName()):\n"
                    + Thread.callStackSymbols.joined(separator: "\n"))
        }
    }

    public static func watched<O: ObservableObject>(_ object: O) -> O
    where O.ObjectWillChangePublisher == ObservableObjectPublisher {
        let entry = Kept(object, watch(object))
        kept.withLock { kept in
            kept.removeAll { $0.object == nil }
            kept.append(entry)
        }
        return object
    }

    public static let unifiedLog: @Sendable (String) -> Void = { told in
        for chunk in ExceptionLog.chunked(told.components(separatedBy: "\n")) { logger.error("\(chunk, privacy: .public)") }
    }

    private static let logger = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")

    private final class Kept: @unchecked Sendable {
        weak var object: AnyObject?
        let watch: AnyCancellable

        init(_ object: AnyObject, _ watch: AnyCancellable) {
            self.object = object
            self.watch = watch
        }
    }
    private static let kept = OSAllocatedUnfairLock(initialState: [Kept]())
}
