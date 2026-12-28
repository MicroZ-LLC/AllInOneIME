import Foundation
import os

public protocol HangWatching: AnyObject {
    func mainThreadIsAlive()
    func end()
}

public final class HangWatch: HangWatching, @unchecked Sendable {
    public static let checkEvery: TimeInterval = 1
    public static let silentChecksWhenHung = 10

    private let silentChecks = OSAllocatedUnfairLock(initialState: 0)
    private let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.allinoneime.hang-watch", qos: .userInteractive))

    public init(every interval: TimeInterval = HangWatch.checkEvery, hung: @escaping @Sendable () -> Void = HangWatch.endApp) {
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [silentChecks] in
            let silent = silentChecks.withLock { count in
                count += 1
                return count
            }
            if silent == Self.silentChecksWhenHung { hung() }
        }
        timer.activate()
    }

    deinit { timer.cancel() }

    public func mainThreadIsAlive() { silentChecks.withLock { $0 = 0 } }

    public func end() { timer.cancel() }

    @Sendable public static func endApp() {
        fieldLog.fault("the main thread hangs behind a window that covers the screens: ending the app takes the window away")
        abort()
    }
}
