import Foundation
import os

public protocol HangWatching: AnyObject {
    func mainThreadIsAlive()
    func end()
}

public final class HangWatch: HangWatching, @unchecked Sendable {
    public static let checkEvery: TimeInterval = 1
    public static let silentChecksWhenHung = 11

    private let silentChecks = OSAllocatedUnfairLock<Int?>(initialState: 0)
    private let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.allinoneime.hang-watch", qos: .userInteractive))

    public init(every interval: TimeInterval = HangWatch.checkEvery, hung: @escaping @Sendable () -> Void = HangWatch.endApp) {
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler { [silentChecks] in
            silentChecks.withLock { count in
                guard let before = count else { return }
                count = before + 1
                if count == Self.silentChecksWhenHung { hung() }
            }
        }
        timer.activate()
    }

    deinit { timer.cancel() }

    public func mainThreadIsAlive() { silentChecks.withLock { if $0 != nil { $0 = 0 } } }

    public func end() {
        silentChecks.withLock { $0 = nil }
        timer.cancel()
    }

    @Sendable public static func endApp() {
        fieldLog.fault("the main thread hangs behind a window that covers the screens: ending the app takes the window away")
        abort()
    }
}
