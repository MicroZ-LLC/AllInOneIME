import Combine
import Foundation
import os

/// The first time a model a window observes says it will change on a thread other than the main one, told with its
/// type, the thread and the sending stack (0.7.8, after a hang: a write to such a model off the main thread, racing an
/// update of the window on it, makes SwiftUI update the window on the writing thread; an Objective-C exception raised in
/// that update left SwiftUI's lock taken, and the main thread waited for it for good). The write itself was never found,
/// so the input method watches each such model (`watched`) for the next time. Only the type's name, the thread's and the
/// stack's symbols are told: never a value of the model, nothing typed.
public enum OffMainPublishLog {
    /// Watches `object` for as long as the returned cancellable is kept: the first `objectWillChange` sent off the main
    /// thread is told to `report` on the sending thread, with `object`'s type and the sending stack; one sent on the main
    /// thread isn't, and nothing more is told by this watch after the first.
    public static func watch<O: ObservableObject>(_ object: O, report: @escaping @Sendable (String) -> Void = unifiedLog)
        -> AnyCancellable where O.ObjectWillChangePublisher == ObservableObjectPublisher {
        let name = String(describing: type(of: object))
        let told = OSAllocatedUnfairLock(initialState: false)
        return object.objectWillChange.sink { _ in
            guard !Thread.isMainThread, told.withLock({ told in defer { told = true }; return !told }) else { return }
            report("objectWillChange of \(name) sent off the main thread, on \(ExceptionLog.threadName()):\n"
                   + Thread.callStackSymbols.joined(separator: "\n"))
        }
    }

    /// `object`, watched (`watch`, to the unified log) for as long as it lives. Called where the input method makes a
    /// model a window observes (`static let shared = OffMainPublishLog.watched(…)`), so watching never makes one earlier.
    public static func watched<O: ObservableObject>(_ object: O) -> O
        where O.ObjectWillChangePublisher == ObservableObjectPublisher {
        let entry = Kept(object, watch(object))
        kept.withLock { kept in
            kept.removeAll { $0.object == nil }  // the watches of models gone since
            kept.append(entry)
        }
        return object
    }

    /// The default report: the unified log, the input method's subsystem, public (a type's name, a thread's and symbols),
    /// in pieces the log keeps whole (`ExceptionLog.chunked`).
    public static let unifiedLog: @Sendable (String) -> Void = { told in
        for chunk in ExceptionLog.chunked(told.components(separatedBy: "\n")) { logger.error("\(chunk, privacy: .public)") }
    }

    private static let logger = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")

    /// A watch `watched` keeps, until its object is gone.
    private final class Kept: @unchecked Sendable {  // set once as it's made; a weak reference is read atomically
        weak var object: AnyObject?
        let watch: AnyCancellable

        init(_ object: AnyObject, _ watch: AnyCancellable) {
            self.object = object
            self.watch = watch
        }
    }
    private static let kept = OSAllocatedUnfairLock(initialState: [Kept]())
}
